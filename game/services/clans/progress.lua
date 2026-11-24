-- game/services/clans/progress.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_fields = require("services.user.fields")
local resource_type_id = require("states.resource.type_id")
local resource_id_type = require("states.resource.id_type")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

-- TODO: вынести тут все в states
local QUEST_ORDER = {
    "damage",
    "destroy_units",
    "build",
    "upgrade",
    "demolish",
    "capture",
    "buy_cells",
    "unit_military",
    "spend_energy",
    "mine",
    "instant_sell",
    "military_build"
}

local REQUIREMENTS = {
    damage = 10000,
    destroy_units = 500,
    build = 100,
    upgrade = 50,
    demolish = 50,
    capture = 25,
    buy_cells = 15,
    unit_military = 1000,
    spend_energy = 100,
    mine = 20000,
    instant_sell = 5000,
    military_build = 10
}

local REWARDS = {
    damage = { wood = 30, stone = 20, iron = 10, gold = 0 },
    destroy_units = { wood = 25, stone = 20, iron = 10, gold = 0 },
    build = { wood = 40, stone = 20, iron = 0, gold = 0 },
    upgrade = { wood = 30, stone = 20, iron = 10, gold = 0 },
    demolish = { wood = 30, stone = 20, iron = 0, gold = 0 },
    capture = { wood = 20, stone = 25, iron = 10, gold = 0 },
    buy_cells = { wood = 20, stone = 30, iron = 10, gold = 0 },
    unit_military = { wood = 40, stone = 0, iron = 20, gold = 0 },
    spend_energy = { wood = 20, stone = 20, iron = 0, gold = 0 },
    mine = { wood = 40, stone = 20, iron = 10, gold = 0 },
    instant_sell = { wood = 0, stone = 20, iron = 15, gold = 5 },
    military_build = { wood = 0, stone = 0, iron = 40, gold = 10 }
}

local round2 = function (value)
    return math.floor(value * 100 + 0.5) / 100
end

local scale = function (level)
    if type(level) ~= "number" or level % 1 ~= 0 or level < 0 then
        return 1
    end
    return math.floor(2 ^ level)
end

local quest_row = function (quest_key, level, progress)
    local factor = scale(level)
    local base_reward = REWARDS[quest_key]
    local rewards = {}

    for resource_id = 0, resource_type_id.gold do
        local name = resource_id_type[resource_id]
        rewards[name] = math.floor((base_reward[name] or 0) * factor)
    end

    return {
        quest_key = quest_key,
        level = level,
        requirement = math.floor((REQUIREMENTS[quest_key] or 0) * factor),
        progress = progress,
        energy = factor,
        rewards = rewards
    }
end

local init_quests = function (clan_id)
    for i = 1, #QUEST_ORDER do
        local res, err = sqlite:execute([[
            INSERT INTO clan_quests (clan_id, quest_key, level, progress)
            VALUES (?, ?, 0, 0)
        ]], clan_id, QUEST_ORDER[i])

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось создать квест клана. clan_id: %d, quest_key: %s, код: %s, ошибка: %s",
                    clan_id, tostring(QUEST_ORDER[i]), tostring(res), tostring(err or sqlite:errmsg())))
            return nil, "clans.create_failed"
        end
    end

    return true
end

local pay_rewards = function (clan_id, quest_key, level, pushes)
    local factor = scale(level)
    local base_reward = REWARDS[quest_key]
    local energy_reward = factor

    local members_stmt, members_err = sqlite:prepare([[
        SELECT user_id FROM clan_members WHERE clan_id = ? AND role != 'ex'
    ]])

    if not members_stmt then
        logs:write("error", string.format(
            "[services/clans/progress.lua] Не удалось подготовить запрос участников. clan_id: %d, ошибка: %s",
                clan_id, tostring(members_err or sqlite:errmsg())))
        return
    end

    members_stmt:bind_values(clan_id)

    local member_ids = {}

    for row in members_stmt:nrows() do
        if type(row.user_id) == "number" and row.user_id % 1 == 0 then
            member_ids[#member_ids + 1] = row.user_id
        end
    end

    for i = 1, #member_ids do
        local member_id = member_ids[i]

        local energy_res, energy_err = sqlite:execute([[
            UPDATE users
            SET energy = CASE WHEN energy + ? > ? THEN ? ELSE energy + ? END
            WHERE id = ?
        ]], energy_reward, 72, 72, energy_reward, member_id)

        if energy_res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось начислить энергию. clan_id: %d, user_id: %d, ошибка: %s",
                    clan_id, member_id, tostring(energy_err or sqlite:errmsg())))
        end

        local warehouse_stmt, warehouse_err = sqlite:prepare([[
            SELECT wood, stone, iron, gold, limit_resources
            FROM users
            WHERE id = ?
        ]])

        if not warehouse_stmt then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось подготовить запрос склада. clan_id: %d, user_id: %d, ошибка: %s",
                    clan_id, member_id, tostring(warehouse_err or sqlite:errmsg())))
            return
        end

        warehouse_stmt:bind_values(member_id)
        local step = warehouse_stmt:step()

        if step == sqlite.ROW then
            local reward_clauses = {}
            local reward_values = {}

            for resource_id = 0, resource_type_id.gold do
                local name = resource_id_type[resource_id]
                local reward = math.floor((base_reward[name] or 0) * factor)

                if reward > 0 then
                    local have = warehouse_stmt:get_value(resource_id)
                    local limit = warehouse_stmt:get_value(4)

                    if type(have) == "number" and have >= 0
                        and type(limit) == "number" and limit >= 0 then
                        local space = limit - have

                        if space > 0 then
                            local add_value = reward

                            if add_value > space then
                                add_value = space
                            end

                            local clause = user_fields.add[resource_id]

                            if add_value > 0 and clause then
                                reward_clauses[#reward_clauses + 1] = clause
                                reward_values[#reward_values + 1] = add_value
                            end
                        end
                    end
                end
            end

            if #reward_clauses > 0 then
                local reward_args = {}

                for i = 1, #reward_values do
                    reward_args[i] = reward_values[i]
                end

                reward_args[#reward_args + 1] = member_id

                local set_res, set_err = sqlite:execute(
                    "UPDATE users SET " .. table.concat(reward_clauses, ", ") .. " WHERE id = ?",
                        table.unpack(reward_args, 1, #reward_args))

                if set_res ~= sqlite.DONE then
                    logs:write("error", string.format(
                        "[services/clans/progress.lua] Не удалось начислить ресурсы. clan_id: %d, user_id: %d, ошибка: %s",
                            clan_id, member_id, tostring(set_err or sqlite:errmsg())))
                end
            end
        elseif step ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Ошибка чтения склада игрока. clan_id: %d, user_id: %d, код: %s",
                    clan_id, member_id, tostring(step)))
        end

        pushes[#pushes + 1] = member_id
    end
end

local add = function (user_id, quest_key, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        return
    end

    if type(quest_key) ~= "string" or REQUIREMENTS[quest_key] == nil then
        logs:write("warning", string.format(
            "[services/clans/progress.lua] Неизвестный квест. user_id: %d, quest_key: %s",
                user_id, tostring(quest_key)))
        return
    end

    if type(amount) ~= "number" or amount <= 0 then
        return
    end

    amount = round2(amount)

    if amount <= 0 then
        return
    end

    local pushes = {}

    local tx_callback = function ()
        local clan_stmt, clan_err = sqlite:prepare([[
            SELECT clan_id
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not clan_stmt then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(clan_err or sqlite:errmsg())))
            error("clans.progress_prepare_failed")
        end

        clan_stmt:bind_values(user_id)
        local clan_res = clan_stmt:step()

        if clan_res == sqlite.DONE then
            return
        end

        if clan_res ~= sqlite.ROW then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Ошибка чтения членства. user_id: %d, код: %s",
                    user_id, tostring(clan_res)))
            error("clans.progress_execute_failed")
        end

        local clan_id = clan_stmt:get_value(0)

        if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Некорректный id клана. user_id: %d, clan_id: %s",
                    user_id, tostring(clan_id)))
            error("clans.progress_data_invalid")
        end

        local quest_stmt, quest_err = sqlite:prepare([[
            SELECT level, progress
            FROM clan_quests
            WHERE clan_id = ? AND quest_key = ?
        ]])

        if not quest_stmt then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось подготовить запрос квеста. clan_id: %d, quest_key: %s, ошибка: %s",
                    clan_id, quest_key, tostring(quest_err or sqlite:errmsg())))
            error("clans.progress_prepare_failed")
        end

        quest_stmt:bind_values(clan_id, quest_key)
        local quest_res = quest_stmt:step()

        if quest_res == sqlite.DONE then
            logs:write("warning", string.format(
                "[services/clans/progress.lua] Квест клана не найден. clan_id: %d, quest_key: %s",
                    clan_id, quest_key))
            return
        end

        if quest_res ~= sqlite.ROW then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Ошибка чтения квеста. clan_id: %d, quest_key: %s, код: %s",
                    clan_id, quest_key, tostring(quest_res)))
            error("clans.progress_execute_failed")
        end

        local level = quest_stmt:get_value(0)
        local progress = quest_stmt:get_value(1)

        if type(level) ~= "number" or level % 1 ~= 0 or level < 0
            or type(progress) ~= "number" or progress < 0 then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Некорректные данные квеста. clan_id: %d, quest_key: %s, level: %s, progress: %s",
                    clan_id, quest_key, tostring(level), tostring(progress)))
            error("clans.progress_data_invalid")
        end

        local requirement = math.floor(REQUIREMENTS[quest_key] * scale(level))
        local new_progress = round2(progress + amount)

        if new_progress < requirement then
            local upd_res, upd_err = sqlite:execute([[
                UPDATE clan_quests
                SET progress = ?
                WHERE clan_id = ? AND quest_key = ? AND level = ?
            ]], new_progress, clan_id, quest_key, level)

            if upd_res ~= sqlite.DONE then
                logs:write("error", string.format(
                    "[services/clans/progress.lua] Не удалось обновить прогресс. clan_id: %d, quest_key: %s, код: %s, ошибка: %s",
                        clan_id, quest_key, tostring(upd_res), tostring(upd_err or sqlite:errmsg())))
                error("clans.progress_execute_failed")
            end

            return
        end

        local done_res, done_err = sqlite:execute([[
            UPDATE clan_quests
            SET level = level + 1, progress = 0
            WHERE clan_id = ? AND quest_key = ? AND level = ?
        ]], clan_id, quest_key, level)

        if done_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            logs:write("error", string.format(
                "[services/clans/progress.lua] Не удалось повысить уровень квеста. clan_id: %d, quest_key: %s, уровень: %d, код: %s, ошибка: %s",
                    clan_id, quest_key, level, tostring(done_res), tostring(done_err or sqlite:errmsg())))
            error("clans.progress_execute_failed")
        end

        pay_rewards(clan_id, quest_key, level, pushes)

        logs:write("info", string.format(
            "[services/clans/progress.lua] Квест клана выполнен. clan_id: %d, quest_key: %s, уровень: %d, требование: %d",
                clan_id, quest_key, level, requirement))
    end

    local ok, tx_err = transaction("services/clans/progress.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/clans/progress.lua] Прогресс квеста не зачтён. user_id: %d, quest_key: %s, amount: %s, ошибка: %s",
                user_id, quest_key, tostring(amount), tostring(tx_err)))
        return
    end

    for i = 1, #pushes do
        messages.send(pushes[i], ws_constants.user_get_data)
    end
end

local exports = {}

exports.add = add
exports.init_quests = init_quests
exports.quest_row = quest_row
exports.QUEST_ORDER = QUEST_ORDER
exports.REQUIREMENTS = REQUIREMENTS
exports.REWARDS = REWARDS
exports.scale = scale

return exports