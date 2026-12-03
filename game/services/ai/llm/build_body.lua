-- game/services/ai/llm/build_body.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local states_ai_limit = require("states.ai.limit")
local constants = require("services.ai.llm.constants")

local build_body = function (provider, model_slug, system, messages, thinking)
    if type(provider) ~= "table" then
        logs:write("warning", "[services/ai/llm/build_body.lua] Некорректный провайдер при сборке тела запроса")
        return nil, "ai.provider_invalid"
    end

    if type(model_slug) ~= "string" or model_slug == "" then
        logs:write("warning", "[services/ai/llm/build_body.lua] Некорректный идентификатор модели")
        return nil, "ai.request_failed"
    end

    if type(messages) ~= "table" or #messages == 0 then
        logs:write("warning", "[services/ai/llm/build_body.lua] Пустой список сообщений при сборке тела запроса")
        return nil, "ai.request_failed"
    end

    local max_tokens = states_ai_limit.max_tokens

    if type(provider.max_tokens) == "number" and provider.max_tokens > 0 then
        max_tokens = provider.max_tokens
    end

    local body = {
        model = model_slug,
        stream = false,
        max_tokens = max_tokens
    }

    if provider.parser == "anthropic" then
        body.system = system
        body.messages = messages

        local budget = constants.thinking_budgets[thinking]

        if budget then
            body.thinking = {
                type = "enabled",
                budget_tokens = budget
            }

            if max_tokens <= budget then
                body.max_tokens = budget + constants.anthropic_thinking_extra_tokens
            end
        end
    else
        local with_system = {
            {
                role = "system",
                content = system
            }
        }

        for i = 1, #messages do
            with_system[i + 1] = messages[i]
        end

        body.messages = with_system

        if constants.thinking_valid[thinking] then
            body.reasoning_effort = thinking
        end
    end

    if type(provider.extra) == "table" then
        for key, value in pairs(provider.extra) do
            body[key] = value
        end
    end

    local ok, encoded = pcall(cjson.encode, body)

    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/ai/llm/build_body.lua] Не удалось закодировать тело запроса. модель: %s, ошибка: %s",
                tostring(model_slug), tostring(encoded)))
        return nil, "ai.request_failed"
    end

    return encoded
end

return build_body