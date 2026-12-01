-- game/services/bots/context.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local user_get = require("services.user.get")
local quests_info = require("services.quests.info")
local pacts_active = require("services.pacts.active")
local pacts_incoming = require("services.pacts.incoming")
local bots_config = require("services.bots.config")
local bots_modules = require("services.bots.modules.init")
local sanitize = require("services.bots.sanitize").sanitize

local build_short = {
    [0] = "capital",
    [1] = "logger",
    [2] = "quarry",
    [3] = "metallurgical",
    [4] = "gold",
    [5] = "bank",
    [6] = "warehouse",
    [7] = "fortress",
    [8] = "housing",
    [9] = "barracks",
    [10] = "tank",
    [11] = "gunner"
}

local unit_short = {
    [0] = "unit",
    [1] = "tank",
    [2] = "artillery",
    [3] = "nuclear_artillery"
}

local resource_names = {
    [0] = "wood",
    [1] = "stone",
    [2] = "iron",
    [3] = "gold"
}

local state_prices = { wood = 1, stone = 1.5, iron = 2.5, gold = 5 }

local now = os.time

local add_player = function (players, player_ids, id)
    if type(id) ~= "number" or id % 1 ~= 0 then
        return
    end

    local key = tostring(id)

    if players[key] then
        return
    end

    players[key] = "id_" .. id
    player_ids[#player_ids + 1] = id
end

local resolve_names = function (players, player_ids)
    if #player_ids == 0 then
        return
    end

    local chunks = {}
    local chunk_size = 90

    for i = 1, #player_ids, chunk_size do
        local chunk = {}

        for j = i, math.min(i + chunk_size - 1, #player_ids) do
            chunk[#chunk + 1] = player_ids[j]
        end

        chunks[#chunks + 1] = chunk
    end

    for c = 1, #chunks do
        local chunk = chunks[c]
        local placeholders = {}

        for i = 1, #chunk do
            placeholders[i] = "?"
        end

        local sql = "SELECT id, username FROM users WHERE id IN (" .. table.concat(placeholders, ",") .. ")"
        local stmt, err = sqlite:prepare(sql)

        if not stmt then
            logs:write("error", string.format(
                "[services/bots/context.lua] Не удалось подготовить запрос имён игроков. ошибка: %s",
                    tostring(err or sqlite:errmsg())))
            return
        end

        stmt:bind_values(table.unpack(chunk, 1, #chunk))

        for row in stmt:nrows() do
            if type(row.username) == "string" and row.username ~= "" then
                players[tostring(row.id)] = sanitize(row.username)
            end
        end
    end
end

local cell_object = function (row)
    local obj = { x = row.x, y = row.y }

    if type(row.user_id) == "number" and row.user_id ~= -1 then
        obj.o = row.user_id
    end

    if type(row.invader_id) == "number" then
        obj.iv = row.invader_id
    end

    if type(row.build_type) == "number" then
        local build_name = build_short[row.build_type] or ("b" .. row.build_type)

        obj.b = build_name .. ":" .. tostring(row.build_level or 1)

        if type(row.build_timer) == "number" and row.build_timer > now() then
            obj.bt = 1
        end
    end

    if type(row.army_type) == "number" and type(row.army_count) == "number" then
        local unit_name = unit_short[row.army_type] or ("u" .. row.army_type)

        obj.a = unit_name .. ":" .. tostring(row.army_count)
    end

    if type(row.army_id) == "number" and row.army_id ~= -1 and row.army_id ~= row.user_id then
        obj.ao = row.army_id
    end

    if type(row.unit_timer) == "number" and row.unit_timer > now() then
        obj.ut = 1
    end

    return obj
end

local select_cells = function (sql, params)
    local stmt, err = sqlite:prepare(sql)

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос клеток. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if #params > 0 then
        stmt:bind_values(table.unpack(params, 1, #params))
    end

    local rows = {}

    for row in stmt:nrows() do
        if type(row.x) == "number" and type(row.y) == "number" then
            rows[#rows + 1] = row
        end
    end

    return rows
end

local load_cells = function (user_id, clan_member_ids)
    local own_sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells WHERE user_id = ?
    ]]

    local captured_sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells WHERE invader_id = ?
    ]]

    local own, own_err = select_cells(own_sql, { user_id })

    if not own then
        return nil, own_err
    end

    local captured, captured_err = select_cells(captured_sql, { user_id })

    if not captured then
        return nil, captured_err
    end

    local clanmate_cells = {}

    if #clan_member_ids > 0 then
        local placeholders = {}

        for i = 1, #clan_member_ids do
            placeholders[i] = "?"
        end

        local clan_sql = [[
            SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
                army_id, army_type, army_count, unit_timer
            FROM cells
            WHERE user_id IN (]] .. table.concat(placeholders, ",") .. [[)
            LIMIT 150
        ]]

        local loaded = select_cells(clan_sql, clan_member_ids)

        if type(loaded) == "table" then
            clanmate_cells = loaded
        end
    end

    return own, captured, clanmate_cells
end

local radius_cells = function (own, captured, radius)
    local centers = {}

    for i = 1, #own do
        if own[i].invader_id == nil then
            centers[#centers + 1] = own[i]
        end
    end

    for i = 1, #captured do
        centers[#centers + 1] = captured[i]
    end

    if #centers == 0 then
        return {}
    end

    local minx, miny = centers[1].x, centers[1].y
    local maxx, maxy = minx, miny

    local marked = {}
    local marked_list = {}

    for i = 1, #centers do
        local cx = centers[i].x
        local cy = centers[i].y

        if cx < minx then minx = cx end
        if cx > maxx then maxx = cx end
        if cy < miny then miny = cy end
        if cy > maxy then maxy = cy end

        for dx = -radius, radius do
            for dy = -radius, radius do
                if dx * dx + dy * dy <= radius * radius then
                    local key = (cx + dx) .. "," .. (cy + dy)

                    if not marked[key] then
                        marked[key] = true
                        marked_list[#marked_list + 1] = key
                    end
                end
            end
        end
    end

    local sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells
        WHERE x BETWEEN ? AND ? AND y BETWEEN ? AND ?
    ]]

    local rows, rows_err = select_cells(sql, { minx - radius, maxx + radius, miny - radius, maxy + radius })

    if not rows then
        return {}, rows_err
    end

    local result = {}

    for i = 1, #rows do
        local row = rows[i]

        if marked[row.x .. "," .. row.y] then
            result[#result + 1] = row
        end
    end

    return result
end

local load_self = function (user, clan_id)
    local self_data = {
        my_id = user.id,
        my_name = sanitize(user.username),
        capital = { user.capital_X, user.capital_Y },
        money = user.money,
        money_cap = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        storage_cap = user.limit_resources,
        cell_price = type(user.creation_cost) == "number" and user.creation_cost or 1,
        military_used = user.military,
        military_cap = user.limit_military,
        squads = { used = user.count_squads, cap = user.limit_squads },
        units = {
            unit = user.count_unit,
            tank = user.count_tank,
            artillery = user.count_artillery,
            nuclear_artillery = user.count_nuclear_artillery
        },
        buildings = {
            logger = user.count_build_logger,
            quarry = user.count_build_quarry,
            metallurgical = user.count_build_metallurgical,
            gold = user.count_build_gold,
            bank = user.count_build_bank,
            warehouse = user.count_build_warehouse,
            housing = user.count_build_housing,
            fortress = user.count_build_fortress,
            barracks = user.count_build_barracks,
            tank = user.count_build_tank,
            gunner = user.count_build_gunner
        },
        cells = user.count_cells,
        captured = user.captured_territories,
        value = user.value,
        state_prices = state_prices
    }

    if type(clan_id) == "number" then
        local stmt, err = sqlite:prepare([[
            SELECT c.name, c.bank, cm.role, cm.contribution
            FROM clans c
            LEFT JOIN clan_members cm ON cm.clan_id = c.id AND cm.user_id = ?
            WHERE c.id = ?
            LIMIT 1
        ]])

        if stmt then
            stmt:bind_values(user.id, clan_id)

            if stmt:step() == sqlite.ROW then
                self_data.clan = {
                    id = clan_id,
                    name = sanitize(stmt:get_value(0)),
                    bank = stmt:get_value(1),
                    my_role = stmt:get_value(2) or "member",
                    my_contribution = stmt:get_value(3) or 0
                }
            end
        else
            logs:write("error", string.format(
                "[services/bots/context.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                    user.id, tostring(err or sqlite:errmsg())))
        end
    end

    return self_data
end

local load_market = function (user_id)
    local stats = {}

    local stmt, err = sqlite:prepare([[
        SELECT resource_id, AVG(price) AS avg_price, MIN(price) AS min_price,
            MAX(price) AS max_price, COUNT(*) AS lots, SUM(amount) AS total
        FROM market_lots
        WHERE amount > 0
        GROUP BY resource_id
    ]])

    if stmt then
        for row in stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3 then
                stats[rid] = {
                    avg = math.floor((row.avg_price or 0) * 100 + 0.5) / 100,
                    min = row.min_price,
                    max = row.max_price,
                    lots = row.lots,
                    total = row.total,
                    offers = {}
                }
            end
        end
    else
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос статистики рынка. ошибка: %s",
                tostring(err or sqlite:errmsg())))
    end

    local offers_stmt, offers_err = sqlite:prepare([[
        SELECT id, resource_id, price, amount
        FROM market_lots
        WHERE amount > 0 AND seller_id != ?
        ORDER BY resource_id ASC, price ASC, id ASC
        LIMIT 240
    ]])

    if offers_stmt then
        offers_stmt:bind_values(user_id)

        local offers_count = { [0] = 0, [1] = 0, [2] = 0, [3] = 0 }

        for row in offers_stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3
                and offers_count[rid] < 6 then
                offers_count[rid] = offers_count[rid] + 1

                local stat = stats[rid]

                if stat then
                    stat.offers[#stat.offers + 1] = {
                        lot_id = row.id,
                        price = row.price,
                        amount = row.amount
                    }
                end
            end
        end
    else
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос офферов рынка. ошибка: %s",
                tostring(offers_err or sqlite:errmsg())))
    end

    local market = {}

    for rid = 0, 3 do
        if stats[rid] then
            market[resource_names[rid]] = stats[rid]
        end
    end

    local my_lots_stmt, my_err = sqlite:prepare([[
        SELECT id, resource_id, price, amount
        FROM market_lots
        WHERE seller_id = ? AND amount > 0
        ORDER BY id ASC
        LIMIT 50
    ]])

    local my_lots = {}

    if my_lots_stmt then
        my_lots_stmt:bind_values(user_id)

        for row in my_lots_stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3 then
                my_lots[#my_lots + 1] = {
                    lot_id = row.id,
                    resource = resource_names[rid] or tostring(rid),
                    price = row.price,
                    amount = row.amount
                }
            end
        end
    else
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос своих лотов. user_id: %d, ошибка: %s",
                user_id, tostring(my_err or sqlite:errmsg())))
    end

    return market, my_lots
end

local load_clans = function (limit)
    local stmt, err = sqlite:prepare([[
        SELECT c.id, c.name, COUNT(cm.user_id) AS members, c.bank
        FROM clans c
        LEFT JOIN clan_members cm ON cm.clan_id = c.id AND cm.role != 'ex'
        GROUP BY c.id
        ORDER BY c.bank DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос списка кланов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return {}
    end

    stmt:bind_values(limit)

    local clans = {}

    for row in stmt:nrows() do
        clans[#clans + 1] = {
            id = row.id,
            name = sanitize(row.name),
            members = row.members,
            bank = row.bank
        }
    end

    return clans
end

local load_messages = function (conversation_id, limit)
    local stmt, err = sqlite:prepare([[
        SELECT sender_id, body
        FROM messages
        WHERE conversation_id = ?
        ORDER BY id DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос сообщений. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return {}
    end

    stmt:bind_values(conversation_id, limit)

    local messages_list = {}

    for row in stmt:nrows() do
        messages_list[#messages_list + 1] = row
    end

    for i = 1, math.floor(#messages_list / 2) do
        local j = #messages_list + 1 - i
        messages_list[i], messages_list[j] = messages_list[j], messages_list[i]
    end

    return messages_list
end

local mark_read = function (conversation_id, user_id)
    sqlite:execute([[
        UPDATE conversation_members
        SET unread = 0, last_read_at = ?
        WHERE conversation_id = ? AND user_id = ?
    ]], now(), conversation_id, user_id)
end

local mark_read_all = function (user_id, conversation_ids)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_ids) ~= "table" then
        return
    end

    for i = 1, #conversation_ids do
        local conversation_id = conversation_ids[i]

        if type(conversation_id) == "number" then
            mark_read(conversation_id, user_id)
        end
    end
end

local load_direct_chats = function (user_id, read_ids)
    local stmt, err = sqlite:prepare([[
        SELECT cm.conversation_id
        FROM conversation_members cm
        JOIN conversations c ON c.id = cm.conversation_id
        WHERE c.kind = 'direct' AND cm.user_id = ? AND cm.unread > 0
        ORDER BY cm.conversation_id ASC
        LIMIT 30
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос диалогов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return {}
    end

    stmt:bind_values(user_id)

    local chats = {}

    for row in stmt:nrows() do
        local conversation_id = row.conversation_id

        if type(conversation_id) == "number" then
            local peer_stmt = sqlite:prepare([[
                SELECT user_id FROM conversation_members
                WHERE conversation_id = ? AND user_id != ?
                LIMIT 1
            ]])

            local peer_id = nil

            if peer_stmt then
                peer_stmt:bind_values(conversation_id, user_id)

                if peer_stmt:step() == sqlite.ROW then
                    peer_id = peer_stmt:get_value(0)
                end
            end

            chats[#chats + 1] = {
                conversation_id = conversation_id,
                peer_id = peer_id,
                messages = load_messages(conversation_id, 5)
            }

            if read_ids then
                read_ids[#read_ids + 1] = conversation_id
            else
                mark_read(conversation_id, user_id)
            end
        end
    end

    return chats
end

local load_clan_chat = function (user_id, clan_id, read_ids)
    if type(clan_id) ~= "number" then
        return nil
    end

    local clan_stmt = sqlite:prepare("SELECT chat_conversation_id FROM clans WHERE id = ?")

    if not clan_stmt then
        return nil
    end

    clan_stmt:bind_values(clan_id)

    if clan_stmt:step() ~= sqlite.ROW then
        return nil
    end

    local conversation_id = clan_stmt:get_value(0)

    if type(conversation_id) ~= "number" then
        return nil
    end

    local unread_stmt = sqlite:prepare([[
        SELECT unread FROM conversation_members
        WHERE conversation_id = ? AND user_id = ?
        LIMIT 1
    ]])

    if not unread_stmt then
        return nil
    end

    unread_stmt:bind_values(conversation_id, user_id)

    if unread_stmt:step() ~= sqlite.ROW or unread_stmt:get_value(0) == 0 then
        return nil
    end

    local messages_list = load_messages(conversation_id, 5)

    if read_ids then
        read_ids[#read_ids + 1] = conversation_id
    else
        mark_read(conversation_id, user_id)
    end

    return messages_list
end

local load_global_chat = function (seen_id)
    local stmt, err = sqlite:prepare([[
        SELECT c.id, c.sender_id, c.message
        FROM chat_messages c
        WHERE c.id > ? AND c.type = 'user'
        ORDER BY c.id DESC
        LIMIT 5
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось подготовить запрос глобального чата. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return {}, nil
    end

    stmt:bind_values(seen_id)

    local messages_list = {}

    for row in stmt:nrows() do
        messages_list[#messages_list + 1] = row
    end

    for i = 1, math.floor(#messages_list / 2) do
        local j = #messages_list + 1 - i
        messages_list[i], messages_list[j] = messages_list[j], messages_list[i]
    end

    local newest_id = nil

    for i = 1, #messages_list do
        newest_id = messages_list[i].id
    end

    return messages_list, newest_id
end

local format_messages = function (messages_list, players)
    local formatted = {}

    for i = 1, #messages_list do
        local row = messages_list[i]
        local from = "system"

        if type(row.sender_id) == "number" then
            from = players[tostring(row.sender_id)] or ("id_" .. row.sender_id)
        end

        formatted[#formatted + 1] = {
            from = from,
            text = sanitize(row.body or row.message or "")
        }
    end

    return formatted
end

local build = function (user_id, seen_id, defer_read, state)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/bots/context.lua] Некорректный id бота. user_id: %s", tostring(user_id)))
        return nil, "bots.user_id_invalid"
    end

    state = bots_modules.sanitize(state)

    local user, user_err = user_get(user_id)

    if not user then
        return nil, user_err
    end

    local clans_on = bots_modules.enabled(state, "clans")
    local market_on = bots_modules.enabled(state, "market")
    local trade_on = bots_modules.enabled(state, "trade")
    local global_read = bots_modules.tool_enabled(state, "global_chat", "read")
    local clan_chat_read = bots_modules.tool_enabled(state, "clan_chat", "read")
    local private_read = bots_modules.tool_enabled(state, "private_chats", "read")

    local players = {}
    local player_ids = {}

    add_player(players, player_ids, user.id)

    local clan_member_ids = {}

    if clans_on and type(user.clan_members) == "table" then
        clan_member_ids = user.clan_members
    end

    for i = 1, #clan_member_ids do
        add_player(players, player_ids, clan_member_ids[i])
    end

    local quests, quests_err = quests_info(user_id)

    if not quests then
        return nil, quests_err
    end

    local quest_list = {}

    local add_quest_rows = function (rows, is_daily)
        for i = 1, #rows do
            local row = rows[i]

            quest_list[#quest_list + 1] = {
                id = row.id,
                key = row.quest_key,
                level = row.level,
                progress = math.floor(row.progress or 0),
                target = row.target,
                done = row.done == 1,
                daily = is_daily
            }
        end
    end

    add_quest_rows(quests.quests or {}, false)
    add_quest_rows(quests.daily or {}, true)

    local pact_list = {}
    local offer_list = {}

    if bots_modules.enabled(state, "pacts") then
        local active, pacts_err = pacts_active(user_id)

        if not active then
            return nil, pacts_err
        end

        for i = 1, #active do
            add_player(players, player_ids, active[i].peer_id)

            pact_list[#pact_list + 1] = {
                peer_id = active[i].peer_id,
                peer = sanitize(active[i].username),
                days = active[i].days,
                expires_at = active[i].expires_at
            }
        end

        local offers, offers_err = pacts_incoming(user_id)

        if not offers then
            return nil, offers_err
        end

        for i = 1, #offers do
            add_player(players, player_ids, offers[i].sender_id)

            offer_list[#offer_list + 1] = {
                pact_id = offers[i].id,
                from_id = offers[i].sender_id,
                from = sanitize(offers[i].username),
                days = offers[i].days,
                expires_at = offers[i].expires_at
            }
        end
    end

    local own, captured, clanmate_cells = load_cells(user_id, clan_member_ids)

    if not own then
        return nil, captured
    end

    local radius = radius_cells(own, captured, bots_config.radius())

    local cell_list = {}
    local cell_keys = {}

    local push_cells = function (rows)
        for i = 1, #rows do
            local row = rows[i]
            local key = row.x .. "," .. row.y

            if not cell_keys[key] and #cell_list < bots_config.max_cells() then
                cell_keys[key] = true
                cell_list[#cell_list + 1] = cell_object(row)
                add_player(players, player_ids, row.user_id ~= -1 and row.user_id or nil)
                add_player(players, player_ids, row.invader_id)
                add_player(players, player_ids, row.army_id ~= -1 and row.army_id or nil)
            end
        end
    end

    push_cells(own)
    push_cells(captured)
    push_cells(clanmate_cells)
    push_cells(radius)

    local read_ids = defer_read and {} or nil

    local direct_raw = {}
    local clan_raw = nil
    local global_raw, newest_global_id = {}, nil

    if private_read then
        direct_raw = load_direct_chats(user_id, read_ids)
    end

    if clan_chat_read then
        clan_raw = load_clan_chat(user_id, user.clan_id, read_ids)
    end

    if global_read then
        global_raw, newest_global_id = load_global_chat(seen_id)
    end

    for i = 1, #direct_raw do
        add_player(players, player_ids, direct_raw[i].peer_id)

        for j = 1, #direct_raw[i].messages do
            add_player(players, player_ids, direct_raw[i].messages[j].sender_id)
        end
    end

    if clan_raw then
        for j = 1, #clan_raw do
            add_player(players, player_ids, clan_raw[j].sender_id)
        end
    end

    for j = 1, #global_raw do
        add_player(players, player_ids, global_raw[j].sender_id)
    end

    resolve_names(players, player_ids)

    local direct_chats = {}

    for i = 1, #direct_raw do
        direct_chats[i] = {
            peer_id = direct_raw[i].peer_id,
            with = players[tostring(direct_raw[i].peer_id)] or ("id_" .. tostring(direct_raw[i].peer_id or 0)),
            messages = format_messages(direct_raw[i].messages, players)
        }
    end

    local clan_chat = nil

    if clan_raw then
        clan_chat = format_messages(clan_raw, players)
    end

    local global_chat = format_messages(global_raw, players)

    local market = nil
    local my_lots = nil

    if market_on or trade_on then
        market, my_lots = load_market(user_id)
    end

    local clans_list = {}

    if clans_on then
        clans_list = load_clans(bots_config.max_clans())
    end

    local self_data = load_self(user, clans_on and user.clan_id or nil)

    if not clans_on then
        self_data.clan = nil
    end

    local context = {
        you = self_data,
        quests = quest_list,
        cells = cell_list,
        players = players
    }

    if bots_modules.enabled(state, "pacts") then
        context.pacts = pact_list
        context.pact_offers = offer_list
    end

    if clans_on then
        context.clans = clans_list
    end

    if market_on or trade_on then
        context.market = market
        context.my_lots = my_lots
    end

    local chats = {}

    if global_read then
        chats.global = global_chat
    end

    if clan_chat_read then
        chats.clan = clan_chat
    end

    if private_read then
        chats.direct = direct_chats
    end

    if next(chats) ~= nil then
        context.chats = chats
    end

    return context, newest_global_id, read_ids
end

local status = function (user_id)
    local user, user_err = user_get(user_id)

    if not user then
        return nil, user_err
    end

    return {
        money = user.money,
        money_cap = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        storage_cap = user.limit_resources,
        military_used = user.military,
        military_cap = user.limit_military,
        cells = user.count_cells,
        captured = user.captured_territories
    }
end

local encode = function (context)
    for key, value in pairs(context) do
        local ok_section, err = pcall(cjson.encode, value)

        if not ok_section then
            logs:write("error", string.format(
                "[services/bots/context.lua] Секция контекста не кодируется. секция: %s, ошибка: %s",
                    tostring(key), tostring(err)))
            context[key] = nil
        end
    end

    local ok, encoded = pcall(cjson.encode, context)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/context.lua] Не удалось закодировать контекст бота. ошибка: %s",
                tostring(encoded)))
        return nil, "bots.context_encode_failed"
    end

    return encoded
end

local exports = {}

exports.build = build
exports.status = status
exports.encode = encode
exports.mark_read_all = mark_read_all

return exports