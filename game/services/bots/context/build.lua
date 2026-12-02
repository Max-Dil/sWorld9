-- game/services/bots/context/build.lua
local logs = require("luhtp.logs")
local user_get = require("services.user.get")
local quests_info = require("services.quests.info")
local pacts_active = require("services.pacts.active")
local pacts_incoming = require("services.pacts.incoming")
local bots_config = require("services.bots.config")
local bots_modules = require("services.bots.modules.init")
local bots_sanitize = require("services.bots.sanitize")
local bots_context_add_player = require("services.bots.context.add_player")
local bots_context_resolve_names = require("services.bots.context.resolve_names")
local bots_context_load_cells = require("services.bots.context.load_cells")
local bots_context_radius_cells = require("services.bots.context.radius_cells")
local bots_context_append_cells = require("services.bots.context.append_cells")
local bots_context_load_direct_chats = require("services.bots.context.load_direct_chats")
local bots_context_load_clan_chat = require("services.bots.context.load_clan_chat")
local bots_context_load_global_chat = require("services.bots.context.load_global_chat")
local bots_context_format_messages = require("services.bots.context.format_messages")
local bots_context_load_market = require("services.bots.context.load_market")
local bots_context_load_clans = require("services.bots.context.load_clans")
local bots_context_load_self = require("services.bots.context.load_self")

local build = function (user_id, seen_id, defer_read, state)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/build.lua] Некорректный id бота. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    if seen_id ~= nil and (type(seen_id) ~= "number" or seen_id % 1 ~= 0) then
        logs:write("warning",
            string.format("[services/bots/context/build.lua] Некорректный seen_id. User_ID: %d, Seen_ID: %s, Тип: %s",
                user_id, tostring(seen_id), type(seen_id)))
        return nil, "bots.seen_id_invalid"
    end

    if defer_read ~= nil and type(defer_read) ~= "boolean" then
        logs:write("warning",
            string.format("[services/bots/context/build.lua] Параметр defer_read должен быть boolean. User_ID: %d, Тип: %s",
                user_id, type(defer_read)))
        return nil, "bots.defer_read_invalid"
    end

    if state ~= nil and type(state) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/build.lua] Параметр state должен быть таблицей. User_ID: %d, Тип: %s",
                user_id, type(state)))
        return nil, "bots.state_invalid"
    end

    state = bots_modules.sanitize(state)

    local user, user_err = user_get(user_id)

    if not user then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось получить данные игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(user_err)))
        return nil, user_err
    end

    local clans_on = bots_modules.enabled(state, "clans")
    local market_on = bots_modules.enabled(state, "market")
    local trade_on = bots_modules.enabled(state, "trade")
    local pacts_on = bots_modules.enabled(state, "pacts")
    local global_read = bots_modules.tool_enabled(state, "global_chat", "read")
    local clan_chat_read = bots_modules.tool_enabled(state, "clan_chat", "read")
    local private_read = bots_modules.tool_enabled(state, "private_chats", "read")

    local players = {}
    local player_ids = {}

    bots_context_add_player(players, player_ids, user.id)

    local clan_member_ids = {}

    if clans_on and type(user.clan_members) == "table" then
        clan_member_ids = user.clan_members
    end

    for i = 1, #clan_member_ids do
        bots_context_add_player(players, player_ids, clan_member_ids[i])
    end

    local quests, quests_err = quests_info(user_id)

    if not quests then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось получить квесты игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(quests_err)))
        return nil, quests_err
    end

    local quest_list = {}
    local main_quests = quests.quests

    if type(main_quests) == "table" then
        for i = 1, #main_quests do
            local row = main_quests[i]

            quest_list[#quest_list + 1] = {
                id = row.id,
                key = row.quest_key,
                level = row.level,
                progress = math.floor(row.progress or 0),
                target = row.target,
                done = row.done == 1,
                daily = false
            }
        end
    end

    local daily_quests = quests.daily

    if type(daily_quests) == "table" then
        for i = 1, #daily_quests do
            local row = daily_quests[i]

            quest_list[#quest_list + 1] = {
                id = row.id,
                key = row.quest_key,
                level = row.level,
                progress = math.floor(row.progress or 0),
                target = row.target,
                done = row.done == 1,
                daily = true
            }
        end
    end

    local pact_list = nil
    local offer_list = nil

    if pacts_on then
        pact_list = {}
        offer_list = {}

        local active, pacts_err = pacts_active(user_id)

        if not active then
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось получить активные пакты. User_ID: %d, Ошибка: %s",
                    user_id, tostring(pacts_err)))
            return nil, pacts_err
        end

        for i = 1, #active do
            local row = active[i]
            bots_context_add_player(players, player_ids, row.peer_id)

            pact_list[i] = {
                peer_id = row.peer_id,
                peer = bots_sanitize(row.username),
                days = row.days,
                expires_at = row.expires_at
            }
        end

        local offers, offers_err = pacts_incoming(user_id)

        if not offers then
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось получить входящие пакты. User_ID: %d, Ошибка: %s",
                    user_id, tostring(offers_err)))
            return nil, offers_err
        end

        for i = 1, #offers do
            local row = offers[i]
            bots_context_add_player(players, player_ids, row.sender_id)

            offer_list[i] = {
                pact_id = row.id,
                from_id = row.sender_id,
                from = bots_sanitize(row.username),
                days = row.days,
                expires_at = row.expires_at
            }
        end
    end

    local cells_data, cells_err = bots_context_load_cells(user_id, clan_member_ids)

    if not cells_data then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось загрузить клетки игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(cells_err)))
        return nil, cells_err
    end

    local radius, radius_err = bots_context_radius_cells(cells_data.own, cells_data.captured, bots_config.radius())

    if not radius then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось загрузить клетки в радиусе. User_ID: %d, Ошибка: %s",
                user_id, tostring(radius_err)))
        radius = {}
    end

    local now = os.time()
    local max_cells = bots_config.max_cells()
    local cell_list = {}
    local cell_keys = {}

    bots_context_append_cells(cell_list, cell_keys, cells_data.own, max_cells, now, players, player_ids)
    bots_context_append_cells(cell_list, cell_keys, cells_data.captured, max_cells, now, players, player_ids)
    bots_context_append_cells(cell_list, cell_keys, cells_data.clanmate_cells, max_cells, now, players, player_ids)
    bots_context_append_cells(cell_list, cell_keys, radius, max_cells, now, players, player_ids)

    local read_ids = defer_read and {} or nil
    local direct_raw = nil
    local clan_raw = nil
    local global_raw = nil
    local newest_global_id = nil

    if private_read then
        local loaded_direct, direct_err = bots_context_load_direct_chats(user_id, read_ids)

        if loaded_direct then
            direct_raw = loaded_direct
        else
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось загрузить личные чаты. User_ID: %d, Ошибка: %s",
                    user_id, tostring(direct_err)))
            direct_raw = {}
        end
    end

    if clan_chat_read then
        local loaded_clan, clan_err = bots_context_load_clan_chat(user_id, user.clan_id, read_ids)

        if clan_err then
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось загрузить чат клана. User_ID: %d, Ошибка: %s",
                    user_id, tostring(clan_err)))
        else
            clan_raw = loaded_clan
        end
    end

    if global_read then
        local global_data, global_err = bots_context_load_global_chat(seen_id)

        if global_data then
            global_raw = global_data.messages
            newest_global_id = global_data.newest_id
        else
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось загрузить глобальный чат. User_ID: %d, Ошибка: %s",
                    user_id, tostring(global_err)))
            global_raw = {}
        end
    end

    if direct_raw then
        for i = 1, #direct_raw do
            local chat = direct_raw[i]
            bots_context_add_player(players, player_ids, chat.peer_id)

            local msgs = chat.messages

            for j = 1, #msgs do
                bots_context_add_player(players, player_ids, msgs[j].sender_id)
            end
        end
    end

    if clan_raw then
        for j = 1, #clan_raw do
            bots_context_add_player(players, player_ids, clan_raw[j].sender_id)
        end
    end

    if global_raw then
        for j = 1, #global_raw do
            bots_context_add_player(players, player_ids, global_raw[j].sender_id)
        end
    end

    local resolved, resolve_err = bots_context_resolve_names(players, player_ids)

    if not resolved then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось разрешить имена игроков. User_ID: %d, Ошибка: %s",
                user_id, tostring(resolve_err)))
    end

    local self_data, self_err = bots_context_load_self(user, clans_on and user.clan_id or nil)

    if not self_data then
        logs:write("error",
            string.format("[services/bots/context/build.lua] Не удалось собрать профиль игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(self_err)))
        return nil, self_err
    end

    local context = {
        you = self_data,
        quests = quest_list,
        cells = cell_list,
        players = players
    }

    if pacts_on then
        context.pacts = pact_list
        context.pact_offers = offer_list
    end

    if clans_on then
        local clans_list, clans_err = bots_context_load_clans(bots_config.max_clans())

        if clans_list then
            context.clans = clans_list
        else
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось загрузить список кланов. User_ID: %d, Ошибка: %s",
                    user_id, tostring(clans_err)))
            context.clans = {}
        end
    end

    if market_on or trade_on then
        local market_data, market_err = bots_context_load_market(user_id)

        if market_data then
            context.market = market_data.market
            context.my_lots = market_data.my_lots
        else
            logs:write("error",
                string.format("[services/bots/context/build.lua] Не удалось загрузить рынок. User_ID: %d, Ошибка: %s",
                    user_id, tostring(market_err)))
            context.market = {}
            context.my_lots = {}
        end
    end

    if global_read or clan_chat_read or private_read then
        local chats = {}

        if global_read and global_raw then
            local formatted_global, global_fmt_err = bots_context_format_messages(global_raw, players)

            if formatted_global then
                chats.global = formatted_global
            else
                logs:write("error",
                    string.format("[services/bots/context/build.lua] Не удалось форматировать глобальный чат. User_ID: %d, Ошибка: %s",
                        user_id, tostring(global_fmt_err)))
                chats.global = {}
            end
        end

        if clan_chat_read and clan_raw then
            local formatted_clan, clan_fmt_err = bots_context_format_messages(clan_raw, players)

            if formatted_clan then
                chats.clan = formatted_clan
            else
                logs:write("error",
                    string.format("[services/bots/context/build.lua] Не удалось форматировать чат клана. User_ID: %d, Ошибка: %s",
                        user_id, tostring(clan_fmt_err)))
            end
        end

        if private_read and direct_raw then
            local direct_chats = {}

            for i = 1, #direct_raw do
                local chat = direct_raw[i]
                local peer_id = chat.peer_id
                local formatted_direct, direct_fmt_err = bots_context_format_messages(chat.messages, players)

                if not formatted_direct then
                    logs:write("error",
                        string.format("[services/bots/context/build.lua] Не удалось форматировать личный чат. User_ID: %d, Ошибка: %s",
                            user_id, tostring(direct_fmt_err)))
                    formatted_direct = {}
                end

                direct_chats[i] = {
                    peer_id = peer_id,
                    with = players[tostring(peer_id)] or ("id_" .. tostring(peer_id or 0)),
                    messages = formatted_direct
                }
            end

            chats.direct = direct_chats
        end

        if next(chats) ~= nil then
            context.chats = chats
        end
    end

    return context, newest_global_id, read_ids
end

return build