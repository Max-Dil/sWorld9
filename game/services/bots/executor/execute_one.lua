-- game/services/bots/executor/execute_one.lua
local logs = require("luhtp.logs")
local bots_executor_constants = require("services.bots.executor.constants")
local bots_modules = require("services.bots.modules.init")
local good_actions = require("services.bots.good.actions")

local execute_one = function (user_id, action, state)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/executor/execute_one.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/executor/execute_one.lua] action должен быть таблицей. user_id: %d, Тип: %s",
                user_id, type(action)))
        return nil, "bot.action_invalid"
    end

    if state ~= nil and type(state) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/executor/execute_one.lua] state должен быть таблицей или nil. user_id: %d, Тип: %s",
                user_id, type(state)))
        return nil, "bot.state_invalid"
    end

    local raw_act = action.act

    if type(raw_act) ~= "string" then
        raw_act = action.type
    end

    if type(raw_act) ~= "string" then
        raw_act = action.action
    end

    if type(raw_act) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/executor/execute_one.lua] Некорректное поле действия. user_id: %d, act: %s, type: %s, action: %s",
                user_id, tostring(action.act), tostring(action.type), tostring(action.action)))
        return nil, "bot.act_invalid"
    end

    local act = bots_executor_constants.act_aliases[raw_act] or raw_act

    if not bots_executor_constants.core_actions[act] and not good_actions[act]
        and not bots_modules.action_allowed(state, act) then
        return nil, "bot.act_disabled"
    end

    local handler_name, handler_data

    if act == "build" then
        local build_name = action.build

        if type(build_name) ~= "string" then
            build_name = action.building
        end

        local build_type

        if type(build_name) == "string" then
            build_type = bots_executor_constants.build_names[build_name]
                or bots_executor_constants.build_names[bots_executor_constants.build_aliases[build_name]]
        end

        if not build_type then
            return nil, "bot.build_name_invalid"
        end

        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_build_buy"
        handler_data = { x = x, y = y, build_type = build_type }
    elseif act == "upgrade" then
        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_build_upgrade"
        handler_data = { x = x, y = y }
    elseif act == "upgrade_all" then
        local build_name = action.build

        if type(build_name) ~= "string" then
            build_name = action.building
        end

        local build_type

        if type(build_name) == "string" then
            build_type = bots_executor_constants.build_names[build_name]
                or bots_executor_constants.build_names[bots_executor_constants.build_aliases[build_name]]
        end

        if not build_type then
            return nil, "bot.build_name_invalid"
        end

        handler_name = "grid_build_upgrade_all"
        handler_data = { build_type = build_type }
    elseif act == "demolish" then
        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_build_destroy"
        handler_data = { x = x, y = y }
    elseif act == "hire" then
        local unit_name = action.unit

        if type(unit_name) ~= "string" then
            unit_name = action.unit_type
        end

        local army_type

        if type(unit_name) == "string" then
            army_type = bots_executor_constants.unit_names[unit_name]
                or bots_executor_constants.unit_names[bots_executor_constants.unit_aliases[unit_name]]
        end

        if not army_type then
            return nil, "bot.unit_name_invalid"
        end

        local count = action.count

        if type(count) ~= "number" or count % 1 ~= 0 or count < 1 then
            return nil, "bot.count_invalid"
        end

        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_unit_buy"
        handler_data = { x = x, y = y, army_type = army_type, army_count = count }
    elseif act == "move" or act == "attack" then
        local x = action.x
        local y = action.y
        local tx = action.tx
        local ty = action.ty

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0
            or type(tx) ~= "number" or tx % 1 ~= 0 or type(ty) ~= "number" or ty % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = act == "move" and "grid_unit_move" or "grid_unit_attack"
        handler_data = { x = x, y = y, tx = tx, ty = ty }
    elseif act == "split" then
        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        local amount = action.amount

        if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
            return nil, "bot.count_invalid"
        end

        handler_name = "grid_unit_split"
        handler_data = { x = x, y = y, amount = amount }
    elseif act == "buy_cell" then
        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_cell_buy"
        handler_data = { x = x, y = y }
    elseif act == "revolt" then
        local x = action.x
        local y = action.y

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            return nil, "bot.coord_invalid"
        end

        handler_name = "grid_cell_revolt"
        handler_data = { x = x, y = y }
    elseif act == "sell_state" then
        local amounts
        local wood = action.wood
        local stone = action.stone
        local iron = action.iron
        local gold = action.gold

        if type(wood) == "number" and wood % 1 == 0 and wood > 0 then
            amounts = amounts or {}
            amounts.wood = wood
        end

        if type(stone) == "number" and stone % 1 == 0 and stone > 0 then
            amounts = amounts or {}
            amounts.stone = stone
        end

        if type(iron) == "number" and iron % 1 == 0 and iron > 0 then
            amounts = amounts or {}
            amounts.iron = iron
        end

        if type(gold) == "number" and gold % 1 == 0 and gold > 0 then
            amounts = amounts or {}
            amounts.gold = gold
        end

        if not amounts then
            return nil, "bot.nothing_to_sell"
        end

        handler_name = "market_instant_sell"
        handler_data = amounts
    elseif act == "sell_market" then
        local resource = action.resource

        if type(resource) ~= "string" or not bots_executor_constants.resource_names[resource] then
            return nil, "bot.resource_invalid"
        end

        local amount = action.amount

        if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
            return nil, "bot.count_invalid"
        end

        local price = action.price

        if type(price) ~= "number" or price % 1 ~= 0 or price < 1 then
            return nil, "bot.price_invalid"
        end

        handler_name = "market_create"
        handler_data = { resource = resource, amount = amount, price = price }
    elseif act == "buy_market" then
        local lot_id = action.lot_id

        if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1 then
            return nil, "bot.lot_invalid"
        end

        local amount = action.amount

        if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
            return nil, "bot.count_invalid"
        end

        handler_name = "market_buy"
        handler_data = { lot_id = lot_id, amount = amount }
    elseif act == "cancel_lot" then
        local lot_id = action.lot_id

        if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1 then
            return nil, "bot.lot_invalid"
        end

        handler_name = "market_cancel"
        handler_data = { lot_id = lot_id }
    elseif act == "claim_quest" then
        local quest_id = action.quest_id

        if type(quest_id) ~= "number" or quest_id % 1 ~= 0 or quest_id < 1 then
            return nil, "bot.quest_id_invalid"
        end

        handler_name = "quests_claim"
        handler_data = { quest_id = quest_id }
    elseif act == "mail" then
        local recipient = action.to

        if recipient == nil then
            recipient = action.peer
        end

        if recipient == nil then
            recipient = action.peer_id
        end

        local is_int = type(recipient) == "number" and recipient % 1 == 0

        if type(recipient) ~= "string" and not is_int then
            return nil, "bot.recipient_invalid"
        end

        if is_int then
            recipient = math.floor(recipient)
        end

        local text = action.text

        if type(text) ~= "string" or #text < 1 or #text > 1000 then
            text = action.message
        end

        if type(text) ~= "string" or #text < 1 or #text > 1000 then
            return nil, "bot.text_invalid"
        end

        handler_name = "mail_send"
        handler_data = { recipient = recipient, body = text }
    elseif act == "chat" then
        local text = action.text

        if type(text) ~= "string" or #text < 1 or #text > 200 then
            text = action.message
        end

        if type(text) ~= "string" or #text < 1 or #text > 200 then
            return nil, "bot.text_invalid"
        end

        handler_name = "chat_send"
        handler_data = { message = text }
    elseif act == "clan_chat" then
        local text = action.text

        if type(text) ~= "string" or #text < 1 or #text > 1000 then
            text = action.message
        end

        if type(text) ~= "string" or #text < 1 or #text > 1000 then
            return nil, "bot.text_invalid"
        end

        handler_name = "clans_chat_send"
        handler_data = { message = text }
    elseif act == "join_clan" then
        local clan_id = action.clan_id

        if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
            return nil, "bot.clan_id_invalid"
        end

        handler_name = "clans_join"
        handler_data = { clan_id = clan_id }
    elseif act == "leave_clan" then
        handler_name = "clans_leave"
        handler_data = {}
    elseif act == "create_clan" then
        local name = action.name

        if type(name) ~= "string" or #name < 1 or #name > 32 then
            return nil, "bot.clan_name_invalid"
        end

        handler_name = "clans_create"
        handler_data = { name = name }
    elseif act == "clan_deposit" then
        local amount = action.amount

        if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
            return nil, "bot.count_invalid"
        end

        handler_name = "clans_deposit"
        handler_data = { amount = amount }
    elseif act == "pact" then
        local target_id = action.target_id
        local days = action.days

        if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id == 0 then
            return nil, "bot.target_invalid"
        end

        if type(days) ~= "number" or days % 1 ~= 0 or (days ~= 1 and days ~= 3 and days ~= 7) then
            return nil, "bot.days_invalid"
        end

        handler_name = "pact_create"
        handler_data = { target_id = target_id, days = days }
    elseif act == "pact_accept" or act == "pact_decline" then
        local pact_id = action.pact_id

        if type(pact_id) ~= "number" or pact_id % 1 ~= 0 or pact_id < 1 then
            return nil, "bot.pact_id_invalid"
        end

        handler_name = act == "pact_accept" and "pact_accept" or "pact_decline"
        handler_data = { pact_id = pact_id }
    else
        local good_handler = good_actions[act]

        if good_handler then
            local ok, detail = good_handler(user_id, action)

            if ok then
                return true, detail
            end

            return nil, detail or "bot.action_failed"
        end

        local module_handler = bots_modules.action_handler(state, act)

        if module_handler then
            local ok, detail = module_handler(user_id, action)

            if ok then
                return true, detail
            end

            return nil, detail or "bot.action_failed"
        end

        return nil, "bot.act_unknown"
    end

    local handlers = require("rest.ws.handlers.handlers")
    local ws_handler = handlers[handler_name]

    if type(ws_handler) ~= "function" then
        logs:write("error",
            string.format("[services/bots/executor/execute_one.lua] Обработчик действия не найден. user_id: %d, обработчик: %s",
                user_id, tostring(handler_name)))
        return nil, "bot.handler_missing"
    end

    local ws_result = {}
    local fake_ws = { user_id = user_id }
    local call_ok, call_err = pcall(ws_handler, ws_result, handler_data, fake_ws)

    if not call_ok then
        logs:write("error",
            string.format("[services/bots/executor/execute_one.lua] Краш обработчика действия бота. user_id: %d, обработчик: %s, ошибка: %s",
                user_id, tostring(handler_name), tostring(call_err)))
        return nil, "bot.handler_crashed"
    end

    if type(ws_result.error) == "string" then
        return nil, ws_result.error
    end

    return true, ws_result.data
end

return execute_one