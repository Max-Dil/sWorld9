-- game/services/ai/usage/add_ip.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_usage_day_now = require("services.ai.usage.day_now")
local ai_usage_is_valid_ip = require("services.ai.usage.is_valid_ip")

local add_ip = function (ip, bytes)
    if not ai_usage_is_valid_ip(ip) then
        logs:write("warning",
            string.format("[services/ai/usage/add_ip.lua] Некорректный ip. IP: %s, Тип: %s",
                tostring(ip), type(ip)))
        return nil, "ai.usage_failed"
    end

    if type(bytes) ~= "number" or bytes ~= bytes or bytes < 0 or bytes == math.huge then
        logs:write("warning",
            string.format("[services/ai/usage/add_ip.lua] Некорректный размер bytes. IP: %s, Bytes: %s, Тип: %s",
                ip, tostring(bytes), type(bytes)))
        return nil, "ai.usage_failed"
    end

    local day, day_err = ai_usage_day_now()
    if not day then
        logs:write("error",
            string.format("[services/ai/usage/add_ip.lua] Не удалось получить текущий день. IP: %s, Ошибка: %s",
                ip, tostring(day_err)))
        return nil, day_err or "ai.usage_failed"
    end

    local res, err = sqlite:execute([[
        INSERT INTO ai_usage_ip (ip, day, bytes)
        VALUES (?, ?, ?)
        ON CONFLICT (ip, day) DO UPDATE
        SET bytes = bytes + excluded.bytes
    ]], ip, day, bytes)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/ai/usage/add_ip.lua] Не удалось обновить использование по ip. IP: %s, Код: %s, Ошибка: %s",
                ip, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    logs:write("info",
        string.format("[services/ai/usage/add_ip.lua] Обновлено использование ИИ по ip. IP: %s, Day: %d, Bytes: %s",
            ip, day, tostring(bytes)))

    return true
end

return add_ip