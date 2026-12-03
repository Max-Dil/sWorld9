-- game/services/ai/usage/add.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_usage_day_now = require("services.ai.usage.day_now")

local add = function (user_id, bytes, spent, requests)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/usage/add.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.usage_failed"
    end

    if type(bytes) ~= "number" or bytes ~= bytes or bytes < 0 or bytes == math.huge then
        logs:write("warning",
            string.format("[services/ai/usage/add.lua] Некорректный размер bytes. User_ID: %d, Bytes: %s, Тип: %s",
                user_id, tostring(bytes), type(bytes)))
        return nil, "ai.usage_failed"
    end

    if type(spent) ~= "number" or spent ~= spent or spent < 0 or spent == math.huge then
        logs:write("warning",
            string.format("[services/ai/usage/add.lua] Некорректное значение spent. User_ID: %d, Spent: %s, Тип: %s",
                user_id, tostring(spent), type(spent)))
        return nil, "ai.usage_failed"
    end

    if type(requests) ~= "number" or requests < 0 or requests % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/usage/add.lua] Некорректное количество запросов. User_ID: %d, Requests: %s, Тип: %s",
                user_id, tostring(requests), type(requests)))
        return nil, "ai.usage_failed"
    end

    local day, day_err = ai_usage_day_now()
    if not day then
        logs:write("error",
            string.format("[services/ai/usage/add.lua] Не удалось получить текущий день. User_ID: %d, Ошибка: %s",
                user_id, tostring(day_err)))
        return nil, day_err or "ai.usage_failed"
    end

    local res, err = sqlite:execute([[
        INSERT INTO ai_usage (user_id, day, bytes, spent, requests)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (user_id, day) DO UPDATE
        SET bytes = bytes + excluded.bytes,
            spent = spent + excluded.spent,
            requests = requests + excluded.requests
    ]], user_id, day, bytes, spent, requests)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/ai/usage/add.lua] Не удалось обновить использование. User_ID: %d, Код: %s, Ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    logs:write("info",
        string.format("[services/ai/usage/add.lua] Обновлено использование ИИ. User_ID: %d, Day: %d, Bytes: %s, Spent: %s, Requests: %d",
            user_id, day, tostring(bytes), tostring(spent), requests))

    return true
end

return add