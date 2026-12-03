-- game/services/ai/usage/get.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_usage_day_now = require("services.ai.usage.day_now")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/usage/get.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.usage_failed"
    end

    local day, day_err = ai_usage_day_now()
    if not day then
        logs:write("error",
            string.format("[services/ai/usage/get.lua] Не удалось получить текущий день. User_ID: %d, Ошибка: %s",
                user_id, tostring(day_err)))
        return nil, day_err or "ai.usage_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT bytes, spent, requests
        FROM ai_usage
        WHERE user_id = ? AND day = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/usage/get.lua] Не удалось подготовить запрос использования. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    stmt:bind_values(user_id, day)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            bytes = stmt:get_value(0),
            spent = stmt:get_value(1),
            requests = stmt:get_value(2)
        }
    elseif res == sqlite.DONE then
        return {
            bytes = 0,
            spent = 0,
            requests = 0
        }
    end

    logs:write("error",
        string.format("[services/ai/usage/get.lua] Ошибка чтения использования. User_ID: %d, Код: %s, Ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))
    return nil, "ai.usage_failed"
end

return get