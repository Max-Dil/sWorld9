-- game/services/ai/usage/get_ip.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_usage_day_now = require("services.ai.usage.day_now")
local ai_usage_is_valid_ip = require("services.ai.usage.is_valid_ip")

local get_ip = function (ip)
    if not ai_usage_is_valid_ip(ip) then
        logs:write("warning",
            string.format("[services/ai/usage/get_ip.lua] Некорректный ip. IP: %s, Тип: %s",
                tostring(ip), type(ip)))
        return nil, "ai.usage_failed"
    end

    local day, day_err = ai_usage_day_now()
    if not day then
        logs:write("error",
            string.format("[services/ai/usage/get_ip.lua] Не удалось получить текущий день. IP: %s, Ошибка: %s",
                ip, tostring(day_err)))
        return nil, day_err or "ai.usage_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT bytes
        FROM ai_usage_ip
        WHERE ip = ? AND day = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/usage/get_ip.lua] Не удалось подготовить запрос использования по ip. IP: %s, Ошибка: %s",
                ip, tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    stmt:bind_values(ip, day)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return 0
    end

    logs:write("error",
        string.format("[services/ai/usage/get_ip.lua] Ошибка чтения использования по ip. IP: %s, Код: %s, Ошибка: %s",
            ip, tostring(res), tostring(sqlite:errmsg())))
    return nil, "ai.usage_failed"
end

return get_ip