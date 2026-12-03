-- game/services/ai/userdata/load_quests.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_quests_defs = require("states.quests.defs")

local load_quests = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/userdata/load_quests.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.userdata_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT quest_key, level, progress, target, done, is_daily
        FROM user_quests
        WHERE user_id = ?
        ORDER BY is_daily ASC, id ASC
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/userdata/load_quests.lua] Не удалось подготовить запрос квестов. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.userdata_failed"
    end

    stmt:bind_values(user_id)

    local quests = {}
    local count = 0

    while true do
        local res = stmt:step()
        if res == sqlite.DONE then
            break
        end

        if res ~= sqlite.ROW then
            logs:write("error",
                string.format("[services/ai/userdata/load_quests.lua] Ошибка чтения квестов. User_ID: %d, Код: %s, Ошибка: %s",
                    user_id, tostring(res), tostring(sqlite:errmsg())))
            return nil, "ai.userdata_failed"
        end

        local quest_key = stmt:get_value(0)
        local level = stmt:get_value(1)
        local progress = stmt:get_value(2)
        local target = stmt:get_value(3)
        local done = stmt:get_value(4)
        local is_daily = stmt:get_value(5)

        if type(quest_key) == "string" and type(level) == "number" and type(target) == "number" then
            local daily = is_daily == 1
            if type(progress) ~= "number" then
                progress = 0
            end

            local reward = states_quests_defs.reward(quest_key, level, daily)
            if type(reward) == "table" then
                for name, amount in pairs(reward) do
                    if name ~= "energy" and (type(amount) ~= "number" or amount <= 0) then
                        reward[name] = nil
                    end
                end
            else
                reward = nil
            end

            count = count + 1
            quests[count] = {
                key = quest_key,
                level = level,
                progress = progress,
                target = target,
                done = done == 1,
                daily = daily,
                reward = reward
            }
        else
            logs:write("warning",
                string.format("[services/ai/userdata/load_quests.lua] Некорректная запись квеста. User_ID: %d",
                    user_id))
        end
    end

    return quests
end

return load_quests