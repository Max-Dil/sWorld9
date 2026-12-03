-- game/services/ai/usage/limit_for.lua
local logs = require("luhtp.logs")
local states_ai_limit = require("states.ai.limit")

local limit_for = function (is_premium)
    if is_premium ~= nil and type(is_premium) ~= "boolean" then
        logs:write("warning",
            string.format("[services/ai/usage/limit_for.lua] Некорректный флаг премиума. Is_Premium: %s, Тип: %s",
                tostring(is_premium), type(is_premium)))
        return nil, "ai.usage_failed"
    end

    local limit
    if is_premium then
        limit = states_ai_limit.daily_premium
    else
        limit = states_ai_limit.daily
    end

    if type(limit) ~= "number" or limit ~= limit or limit < 0 then
        logs:write("error",
            string.format("[services/ai/usage/limit_for.lua] Некорректное значение лимита в конфигурации. Is_Premium: %s, Limit: %s",
                tostring(is_premium), tostring(limit)))
        return nil, "ai.usage_failed"
    end

    return limit
end

return limit_for