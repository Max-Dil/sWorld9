-- game/services/bots/executor.lua
local logs = require("luhtp.logs")
local bots_config = require("services.bots.config")
local bots_modules = require("services.bots.modules.init")
local sanitize = require("services.bots.sanitize").sanitize
local good = require("services.bots.good")

local build_names = {
    logger = 1,
    quarry = 2,
    metallurgical = 3,
    gold = 4,
    bank = 5,
    warehouse = 6,
    fortress = 7,
    housing = 8,
    barracks = 9,
    tank = 10,
    gunner = 11
}

local build_aliases = {
    mine = "metallurgical",
    gold_mine = "gold",
    house = "housing",
    tank_factory = "tank",
    artillery_factory = "gunner"
}

local unit_names = {
    unit = 0,
    tank = 1,
    artillery = 2,
    nuclear_artillery = 3
}

local unit_aliases = {
    infantry = "unit",
    nuclear = "nuclear_artillery"
}

local act_aliases = {
    instant_sell = "sell_state",
    sell_instant = "sell_state",
    market_sell = "sell_market",
    market_buy = "buy_market",
    unit_buy = "hire",
    buy_unit = "hire",
    hire_units = "hire",
    global_chat = "chat",
    public_chat = "chat",
    chat_global = "chat",
    private_chat = "mail",
    chat_private = "mail",
    direct = "mail",
    direct_chat = "mail",
    chat_clan = "clan_chat"
}

local resource_names = {
    wood = true,
    stone = true,
    iron = true,
    gold = true
}

local core_actions = {
    build = true,
    upgrade = true,
    upgrade_all = true,
    demolish = true,
    hire = true,
    move = true,
    attack = true,
    split = true,
    buy_cell = true,
    revolt = true,
    claim_quest = true
}

local int_valid = function (value)
    return type(value) == "number" and value % 1 == 0
end

local coord_valid = int_valid

local text_valid = function (value, max_len)
    return type(value) == "string" and #value >= 1 and #value <= max_len
end

local chat_text = function (action)
    if text_valid(action.text, 1000) then
        return action.text
    end

    if text_valid(action.message, 1000) then
        return action.message
    end

    return nil
end

local get_int = function (action, key)
    local value = action[key]

    if not int_valid(value) then
        return nil
    end

    return value
end

local get_coord = function (action, key)
    local value = action[key]

    if not coord_valid(value) then
        return nil
    end

    return value
end

local get_name_id = function (action, keys, dict, aliases)
    local name = nil

    for i = 1, #keys do
        name = action[keys[i]]

        if type(name) == "string" then
            break
        end
    end

    if type(name) ~= "string" then
        return nil
    end

    return dict[name] or (aliases and dict[aliases[name]] or nil)
end

local call_handler = function (user_id, handler_name, data)
    local handlers = require("rest.ws.handlers.handlers")
    local handler = handlers[handler_name]

    if type(handler) ~= "function" then
        logs:write("error", string.format(
            "[services/bots/executor.lua] Обработчик действия не найден. user_id: %d, обработчик: %s",
                user_id, tostring(handler_name)))
        return false, "bot.handler_missing"
    end

    local result = {}
    local fake_ws = { user_id = user_id }

    local ok, err = pcall(handler, result, data, fake_ws)

    if not ok then
        logs:write("error", string.format(
            "[services/bots/executor.lua] Краш обработчика действия бота. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return false, "bot.handler_crashed"
    end

    if type(result.error) == "string" then
        return false, result.error
    end

    return true, result.data
end

local describe = function (action, ok, detail)
    local parts = {}

    for key, value in pairs(action) do
        if type(value) == "string" then
            parts[#parts + 1] = key .. "=" .. sanitize(value)
        elseif type(value) == "number" then
            parts[#parts + 1] = key .. "=" .. tostring(value)
        end
    end

    local head = table.concat(parts, ",")

    if #head > 160 then
        head = head:sub(1, 160)
    end

    if ok then
        if type(detail) == "string" and detail ~= "" and detail ~= "module" then
            if #detail > 1500 then
                detail = detail:sub(1, 1500) .. "...(обрезано)"
            end

            return head .. " -> ok " .. detail
        end

        return head .. " -> ok"
    end

    return head .. " -> ERROR " .. tostring(detail)
end

local execute_one = function (user_id, action, state)
    if type(action) ~= "table" then
        return false, "bot.action_invalid"
    end

    local act = act_aliases[action.act] or action.act

    if type(act) ~= "string" then
        return false, "bot.act_invalid"
    end

    if not core_actions[act] and not good.actions[act]
        and not bots_modules.action_allowed(state, act) then
        return false, "bot.act_disabled"
    end

    if act == "build" then
        local build_type = get_name_id(action, { "build", "building" }, build_names, build_aliases)

        if not build_type then
            return false, "bot.build_name_invalid"
        end

        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_build_buy", { x = x, y = y, build_type = build_type })
    end

    if act == "upgrade" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_build_upgrade", { x = x, y = y })
    end

    if act == "upgrade_all" then
        local build_type = get_name_id(action, { "build", "building" }, build_names, build_aliases)

        if not build_type then
            return false, "bot.build_name_invalid"
        end

        return call_handler(user_id, "grid_build_upgrade_all", { build_type = build_type })
    end

    if act == "demolish" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_build_destroy", { x = x, y = y })
    end

    if act == "hire" then
        local army_type = get_name_id(action, { "unit", "unit_type" }, unit_names, unit_aliases)
        local count = get_int(action, "count")
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not army_type then
            return false, "bot.unit_name_invalid"
        end

        if not count or count < 1 then
            return false, "bot.count_invalid"
        end

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_unit_buy",
            { x = x, y = y, army_type = army_type, army_count = count })
    end

    if act == "move" or act == "attack" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")
        local tx = get_coord(action, "tx")
        local ty = get_coord(action, "ty")

        if not x or not y or not tx or not ty then
            return false, "bot.coord_invalid"
        end

        local handler_name = act == "move" and "grid_unit_move" or "grid_unit_attack"

        return call_handler(user_id, handler_name, { x = x, y = y, tx = tx, ty = ty })
    end

    if act == "split" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")
        local amount = get_int(action, "amount")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        if not amount or amount < 1 then
            return false, "bot.count_invalid"
        end

        return call_handler(user_id, "grid_unit_split", { x = x, y = y, amount = amount })
    end

    if act == "buy_cell" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_cell_buy", { x = x, y = y })
    end

    if act == "revolt" then
        local x = get_coord(action, "x")
        local y = get_coord(action, "y")

        if not x or not y then
            return false, "bot.coord_invalid"
        end

        return call_handler(user_id, "grid_cell_revolt", { x = x, y = y })
    end

    if act == "sell_state" then
        local amounts = {}

        for name in pairs(resource_names) do
            local value = action[name]

            if int_valid(value) and value > 0 then
                amounts[name] = value
            end
        end

        if next(amounts) == nil then
            return false, "bot.nothing_to_sell"
        end

        return call_handler(user_id, "market_instant_sell", amounts)
    end

    if act == "sell_market" then
        local resource = action.resource

        if type(resource) ~= "string" or not resource_names[resource] then
            return false, "bot.resource_invalid"
        end

        local amount = get_int(action, "amount")
        local price = get_int(action, "price")

        if not amount or amount < 1 then
            return false, "bot.count_invalid"
        end

        if not price or price < 1 then
            return false, "bot.price_invalid"
        end

        return call_handler(user_id, "market_create",
            { resource = resource, amount = amount, price = price })
    end

    if act == "buy_market" then
        local lot_id = get_int(action, "lot_id")
        local amount = get_int(action, "amount")

        if not lot_id or lot_id < 1 then
            return false, "bot.lot_invalid"
        end

        if not amount or amount < 1 then
            return false, "bot.count_invalid"
        end

        return call_handler(user_id, "market_buy", { lot_id = lot_id, amount = amount })
    end

    if act == "cancel_lot" then
        local lot_id = get_int(action, "lot_id")

        if not lot_id or lot_id < 1 then
            return false, "bot.lot_invalid"
        end

        return call_handler(user_id, "market_cancel", { lot_id = lot_id })
    end

    if act == "claim_quest" then
        local quest_id = get_int(action, "quest_id")

        if not quest_id or quest_id < 1 then
            return false, "bot.quest_id_invalid"
        end

        return call_handler(user_id, "quests_claim", { quest_id = quest_id })
    end

    if act == "mail" then
        local recipient = action.to

        if recipient == nil then
            recipient = action.peer
        end

        if recipient == nil then
            recipient = action.peer_id
        end

        if type(recipient) ~= "string" and not int_valid(recipient) then
            return false, "bot.recipient_invalid"
        end

        if int_valid(recipient) then
            recipient = math.floor(recipient)
        end

        local text = chat_text(action)

        if not text then
            return false, "bot.text_invalid"
        end

        return call_handler(user_id, "mail_send", { recipient = recipient, body = text })
    end

    if act == "chat" then
        local text = chat_text(action)

        if not text or #text > 200 then
            return false, "bot.text_invalid"
        end

        return call_handler(user_id, "chat_send", { message = text })
    end

    if act == "clan_chat" then
        local text = chat_text(action)

        if not text then
            return false, "bot.text_invalid"
        end

        return call_handler(user_id, "clans_chat_send", { message = text })
    end

    if act == "join_clan" then
        local clan_id = get_int(action, "clan_id")

        if not clan_id or clan_id < 1 then
            return false, "bot.clan_id_invalid"
        end

        return call_handler(user_id, "clans_join", { clan_id = clan_id })
    end

    if act == "leave_clan" then
        return call_handler(user_id, "clans_leave", {})
    end

    if act == "create_clan" then
        if not text_valid(action.name, 32) then
            return false, "bot.clan_name_invalid"
        end

        return call_handler(user_id, "clans_create", { name = action.name })
    end

    if act == "clan_deposit" then
        local amount = get_int(action, "amount")

        if not amount or amount < 1 then
            return false, "bot.count_invalid"
        end

        return call_handler(user_id, "clans_deposit", { amount = amount })
    end

    if act == "pact" then
        local target_id = get_int(action, "target_id")
        local days = get_int(action, "days")

        if not target_id or target_id == 0 then
            return false, "bot.target_invalid"
        end

        if not days or (days ~= 1 and days ~= 3 and days ~= 7) then
            return false, "bot.days_invalid"
        end

        return call_handler(user_id, "pact_create", { target_id = target_id, days = days })
    end

    if act == "pact_accept" or act == "pact_decline" then
        local pact_id = get_int(action, "pact_id")

        if not pact_id or pact_id < 1 then
            return false, "bot.pact_id_invalid"
        end

        local handler = act == "pact_accept" and "pact_accept" or "pact_decline"

        return call_handler(user_id, handler, { pact_id = pact_id })
    end

    local good_handler = good.actions[act]

    if good_handler then
        local ok, detail = good_handler(user_id, action)

        if ok then
            return true, detail
        end

        return false, detail or "bot.action_failed"
    end

    local handler = bots_modules.action_handler(state, act)

    if handler then
        local ok, detail = handler(user_id, action)

        if ok then
            return true, detail
        end

        return false, detail or "bot.action_failed"
    end

    return false, "bot.act_unknown"
end

local execute = function (user_id, actions, stage_label, state)
    local results = {}
    local ok_count = 0
    local fail_count = 0
    local total = 0

    if type(actions) == "table" then
        total = #actions
    end

    local limit = bots_config.max_actions()

    if total > limit then
        results[#results + 1] = string.format(
            "TOO MANY ACTIONS (%d given, %d allowed) - extra actions dropped", total, limit)
        total = limit
    end

    local skipped = 0

    for i = 1, total do
        local action = actions[i]

        if type(action) ~= "table" then
            skipped = skipped + 1
        else
            local ok, detail = execute_one(user_id, action, state)

            if ok then
                ok_count = ok_count + 1
            else
                fail_count = fail_count + 1
            end

            results[#results + 1] = describe(action, ok, detail)
        end
    end

    if skipped > 0 then
        results[#results + 1] = string.format("%d malformed entries skipped", skipped)
    end

    local summary = string.format("%s: %d actions, ok %d, failed %d, skipped %d",
        stage_label, total - skipped, ok_count, fail_count, skipped)

    return results, summary
end

local exports = {}

exports.execute = execute
exports.execute_one = execute_one

return exports