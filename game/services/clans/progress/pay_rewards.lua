-- game/services/clans/progress/pay_rewards.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local user_fields = require("services.user.fields.constants")
local resource_type_id = require("states.resource.type_id")
local resource_id_type = require("states.resource.id_type")
local constants = require("services.clans.progress.constants")
local scale = require("services.clans.progress.scale")

local pay_rewards = function (clan_id, quest_key, level, pushes)
    local factor = scale(level)
    local base_reward = constants.REWARDS[quest_key]
    local energy_reward = factor

    local members_stmt, members_err = sqlite:prepare([[
        SELECT user_id FROM clan_members WHERE clan_id = ? AND role != 'ex'
    ]])

    if not members_stmt then
        logs:write("error", string.format(
            "[services/clans/progress/pay_rewards.lua] Не удалось подготовить запрос участников. clan_id: %d, ошибка: %s",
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
                "[services/clans/progress/pay_rewards.lua] Не удалось начислить энергию. clan_id: %d, user_id: %d, ошибка: %s",
                    clan_id, member_id, tostring(energy_err or sqlite:errmsg())))
        end

        local warehouse_stmt, warehouse_err = sqlite:prepare([[
            SELECT wood, stone, iron, gold, limit_resources
            FROM users
            WHERE id = ?
        ]])

        if not warehouse_stmt then
            logs:write("error", string.format(
                "[services/clans/progress/pay_rewards.lua] Не удалось подготовить запрос склада. clan_id: %d, user_id: %d, ошибка: %s",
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
                        "[services/clans/progress/pay_rewards.lua] Не удалось начислить ресурсы. clan_id: %d, user_id: %d, ошибка: %s",
                            clan_id, member_id, tostring(set_err or sqlite:errmsg())))
                end
            end
        elseif step ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/clans/progress/pay_rewards.lua] Ошибка чтения склада игрока. clan_id: %d, user_id: %d, код: %s",
                    clan_id, member_id, tostring(step)))
        end

        pushes[#pushes + 1] = member_id
    end
end

return pay_rewards