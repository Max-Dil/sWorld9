-- services/quests/claim.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local defs = require("states.quests.defs")
local grant = require("services.quests.grant")
local special = require("services.quests.special")
local user_fields = require("services.user.fields")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local pay = function (user_id, rewards)
    local energy = rewards.energy

    if type(energy) == "number" and energy > 0 then
        local res, err = sqlite:execute([[
            UPDATE users
            SET energy = CASE WHEN energy + ? > ? THEN ? ELSE energy + ? END
            WHERE id = ?
        ]], energy, defs.ENERGY_LIMIT, defs.ENERGY_LIMIT, energy, user_id) -- TODO: использовать user.set_key

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/quests/claim.lua] Не удалось начислить энергию. user_id: %d, energy: %d, ошибка: %s",
                    user_id, energy, tostring(err or sqlite:errmsg())))
            return nil, "quests.reward_failed"
        end
    end

    local stmt, err = sqlite:prepare("SELECT wood, stone, iron, gold, limit_resources FROM users WHERE id = ?") -- TODO: использовать user.get_key

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/claim.lua] Не удалось подготовить запрос склада. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    if stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/quests/claim.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "common.player_not_found"
    end

    local limit = stmt:get_value(4)

    if type(limit) ~= "number" or limit < 0 then
        logs:write("error", string.format(
            "[services/quests/claim.lua] Некорректный лимит склада. user_id: %d, limit: %s",
                user_id, tostring(limit)))
        return nil, "common.execute_failed"
    end

    local clauses = {}
    local values = {}
    local paid = { wood = 0, stone = 0, iron = 0, gold = 0 }

    local i = 0

    for resource_id in pairs(defs.resource_names) do
        i = i + 1
        local name = defs.resource_names[resource_id]
        local reward = rewards[name]

        if type(reward) == "number" and reward > 0 then
            local have = stmt:get_value(i - 1)

            if type(have) == "number" and have >= 0 then
                local space = limit - have

                if space > 0 then
                    local amount = reward

                    if amount > space then
                        amount = space
                    end

                    clauses[#clauses + 1] = user_fields.add[resource_id]
                    values[#values + 1] = amount
                    paid[name] = amount
                end
            end
        end
    end

    if #clauses > 0 then
        values[#values + 1] = user_id

        local res, set_err = sqlite:execute(
            "UPDATE users SET " .. table.concat(clauses, ", ") .. " WHERE id = ?",
                table.unpack(values, 1, #values)) -- TODO: использовать user.set_key

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/quests/claim.lua] Не удалось начислить ресурсы. user_id: %d, ошибка: %s",
                    user_id, tostring(set_err or sqlite:errmsg())))
            return nil, "quests.reward_failed"
        end
    end

    return paid
end

local claim = function (user_id, quest_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/quests/claim.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(quest_id) ~= "number" or quest_id % 1 ~= 0 or quest_id < 1 then
        logs:write("warning", string.format(
            "[services/quests/claim.lua] Некорректный id квеста. user_id: %d, quest_id: %s",
                user_id, tostring(quest_id)))
        return nil, "quests.id_invalid"
    end

    local quest_key
    local level
    local is_daily
    local rewards
    local paid
    local unlocked
    local tx_error

    local tx_callback = function ()
        local stmt, err = sqlite:prepare([[
            SELECT quest_key, level, done, is_daily
            FROM user_quests
            WHERE id = ? AND user_id = ?
        ]])

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error", string.format(
                "[services/quests/claim.lua] Не удалось подготовить запрос квеста. user_id: %d, quest_id: %d, ошибка: %s",
                    user_id, quest_id, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(quest_id, user_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "quests.not_found"
            logs:write("warning", string.format(
                "[services/quests/claim.lua] Квест не найден. user_id: %d, quest_id: %d",
                    user_id, quest_id))
            error(tx_error)
        end

        quest_key = stmt:get_value(0)
        level = stmt:get_value(1)
        local done = stmt:get_value(2)
        is_daily = stmt:get_value(3)

        if type(quest_key) ~= "string" or defs.quests[quest_key] == nil
            or type(level) ~= "number" or level < 1 then
            tx_error = "quests.data_invalid"
            logs:write("error", string.format(
                "[services/quests/claim.lua] Некорректные данные квеста. user_id: %d, quest_id: %d, quest_key: %s, level: %s",
                    user_id, quest_id, tostring(quest_key), tostring(level)))
            error(tx_error)
        end

        if done ~= 1 then
            tx_error = "quests.not_done"
            logs:write("warning", string.format(
                "[services/quests/claim.lua] Квест ещё не выполнен. user_id: %d, quest_id: %d, quest_key: %s",
                    user_id, quest_id, quest_key))
            error(tx_error)
        end

        rewards = defs.reward(quest_key, level, is_daily == 1)

        if not rewards then
            tx_error = "quests.data_invalid"
            error(tx_error)
        end

        local paid_ok, pay_err = pay(user_id, rewards)

        if not paid_ok then
            tx_error = pay_err or "quests.reward_failed"
            error(tx_error)
        end

        paid = paid_ok

        local effect = defs.special_for(quest_key, level)

        if effect then
            unlocked = special(user_id, effect)
        end

        local res, del_err = sqlite:execute(
            "DELETE FROM user_quests WHERE id = ? AND user_id = ? AND done = 1", quest_id, user_id)

        if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "quests.claim_failed"
            logs:write("error", string.format(
                "[services/quests/claim.lua] Не удалось удалить квест. user_id: %d, quest_id: %d, код: %s, ошибка: %s",
                    user_id, quest_id, tostring(res), tostring(del_err or sqlite:errmsg())))
            error(tx_error)
        end

        if is_daily ~= 1 then
            local ctx = grant.new_context(user_id)

            if not ctx then
                tx_error = "quests.fill_failed"
                error(tx_error)
            end

            grant.fill(user_id, ctx)
        end
    end

    local ok, tx_err = transaction("services/quests/claim.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/quests/claim.lua] Награда не получена. user_id: %d, quest_id: %d, ошибка: %s",
                user_id, quest_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "quests.claim_failed"
    end

    if unlocked then
        for i = 1, #unlocked do
            local cell = unlocked[i]
            local data = grid_get(cell.x, cell.y)

            if data then
                messages.send_visible("cell_update", data, cell.x, cell.y)
            end
        end
    end

    messages.send(user_id, ws_constants.user_get_data)

    logs:write("info", string.format(
        "[services/quests/claim.lua] Награда за квест получена. user_id: %d, quest_id: %d, quest_key: %s, level: %d, энергия: %d, дерево: %d, камень: %d, железо: %d, золото: %d",
            user_id, quest_id, quest_key, level, rewards.energy, paid.wood, paid.stone, paid.iron, paid.gold))

    return {
        quest_key = quest_key,
        level = level,
        is_daily = is_daily == 1 and 1 or 0,
        energy = rewards.energy,
        wood = paid.wood,
        stone = paid.stone,
        iron = paid.iron,
        gold = paid.gold,
        special = defs.special_for(quest_key, level)
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return claim