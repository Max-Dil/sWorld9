-- game/services/ai/conversation/check_model.lua
local logs = require("luhtp.logs")
local states_ai_provider = require("states.ai.provider")
local states_ai_premium = require("states.ai.premium")
local ai_config_get = require("services.ai.config.get")
local user_get_key = require("services.user.get_key")

local check_model = function (user_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/check_model.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(model_id) ~= "number" or model_id % 1 ~= 0 or not states_ai_provider[model_id] then
        logs:write("warning",
            string.format("[services/ai/conversation/check_model.lua] Неизвестная модель. user_id: %d, model_id: %s",
                user_id, tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    local provider, provider_err = ai_config_get(states_ai_provider[model_id].provider)

    if not provider then
        logs:write("warning",
            string.format("[services/ai/conversation/check_model.lua] Провайдер модели не настроен в .env. model_id: %d, провайдер: %s, ошибка: %s",
                model_id, tostring(states_ai_provider[model_id].provider), tostring(provider_err)))
        return nil, "ai.provider_missing"
    end

    if states_ai_premium[model_id] then
        local is_premium, err = user_get_key(user_id, "is_premium")

        if err then
            logs:write("error",
                string.format("[services/ai/conversation/check_model.lua] Не удалось получить статус премиума. user_id: %d, model_id: %d, ошибка: %s",
                    user_id, model_id, tostring(err)))
            return nil, err
        end

        if is_premium ~= 1 and is_premium ~= true then
            logs:write("warning",
                string.format("[services/ai/conversation/check_model.lua] Модель доступна только с премиумом. user_id: %d, model_id: %d",
                    user_id, model_id))
            return nil, "ai.premium_required"
        end
    end

    return true
end

return check_model