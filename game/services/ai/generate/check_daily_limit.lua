-- game/services/ai/generate/check_daily_limit.lua
local logs = require("luhtp.logs")
local ai_usage_get = require("services.ai.usage.get")
local ai_usage_limit_for = require("services.ai.usage.limit_for")
local ai_usage_is_valid_ip = require("services.ai.usage.is_valid_ip")
local ai_usage_get_ip = require("services.ai.usage.get_ip")
local user_is_premium = require("services.user.is_premium")
local states_ai_limit = require("states.ai.limit")
local ai_generate_insert_limit_message = require("services.ai.generate.insert_limit_message")

local check_daily_limit = function (user_id, conversation_id, model_id, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/check_daily_limit.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/check_daily_limit.lua] Некорректный идентификатор диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/check_daily_limit.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        return nil, "ai.model_invalid"
    end
    if ip ~= nil and type(ip) ~= "string" then
        logs:write("warning",
            string.format("[services/ai/generate/check_daily_limit.lua] Некорректный IP адрес. IP: %s, Тип: %s",
                tostring(ip), type(ip)))
        return nil, "ai.ip_invalid"
    end

    local usage_row, usage_err = ai_usage_get(user_id)
    if not usage_row then
        logs:write("error",
            string.format("[services/ai/generate/check_daily_limit.lua] Не удалось получить статистику использования игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(usage_err)))
        return nil, usage_err or "ai.limit_failed"
    end

    local is_premium, premium_err = user_is_premium(user_id)

    if is_premium == nil then
        logs:write("error",
            string.format("[services/ai/generate/check_daily_limit.lua] Не удалось получить статус премиума. User_ID: %d, Ошибка: %s",
                user_id, tostring(premium_err)))
        return nil, premium_err or "ai.usage_failed"
    end

    local limit, limit_err = ai_usage_limit_for(is_premium)
    if not limit then
        logs:write("error",
            string.format("[services/ai/generate/check_daily_limit.lua] Не удалось получить лимит использования. User_ID: %d, Ошибка: %s",
                user_id, tostring(limit_err)))
        return nil, limit_err or "ai.limit_failed"
    end

    if usage_row.bytes >= limit then
        local limit_result, limit_err = ai_generate_insert_limit_message(user_id, conversation_id, model_id, "user")
        if not limit_result then
            return nil, limit_err or "ai.limit_failed"
        end
        return limit_result
    end

    if ip and ip ~= "unknown" and ai_usage_is_valid_ip(ip) then
        local ip_bytes, ip_err = ai_usage_get_ip(ip)
        if not ip_bytes then
            logs:write("error",
                string.format("[services/ai/generate/check_daily_limit.lua] Не удалось получить статистику использования по IP. User_ID: %d, IP: %s, Ошибка: %s",
                    user_id, ip, tostring(ip_err)))
            return nil, ip_err or "ai.limit_failed"
        end

        if ip_bytes >= states_ai_limit.daily_ip then
            local limit_result, limit_err = ai_generate_insert_limit_message(user_id, conversation_id, model_id, "ip")
            if not limit_result then
                return nil, limit_err or "ai.limit_failed"
            end
            return limit_result
        end
    end

    return false
end

return check_daily_limit