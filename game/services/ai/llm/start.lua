-- game/services/ai/llm/start.lua
local logs = require("luhtp.logs")
local constants = require("services.ai.llm.constants")
local ai_llm_build_body = require("services.ai.llm.build_body")
local ai_llm_get_timeout = require("services.ai.llm.get_timeout")

local req_counter = 0

local start = function (provider, model_slug, system, messages, thinking)
    if type(provider) ~= "table" or type(provider.url) ~= "string" or provider.url == ""
        or type(provider.key) ~= "string" then
        logs:write("warning", "[services/ai/llm/start.lua] Некорректная конфигурация провайдера")
        return nil, "ai.provider_invalid"
    end

    if not provider.url:match("^https?://") then
        logs:write("warning",
            string.format("[services/ai/llm/start.lua] Некорректный URL провайдера. url: %s",
                tostring(provider.url)))
        return nil, "ai.provider_invalid"
    end

    if type(messages) ~= "table" or #messages == 0 then
        logs:write("warning", "[services/ai/llm/start.lua] Пустой список сообщений для запроса")
        return nil, "ai.request_failed"
    end

    local body_json, body_err = ai_llm_build_body(provider, model_slug, system, messages, thinking)

    if not body_json then
        return nil, body_err
    end

    local headers
    if provider.parser == "anthropic" then
        headers = {
            ["x-api-key"] = provider.key,
            ["anthropic-version"] = constants.anthropic_version,
            ["Content-Type"] = "application/json"
        }
    else
        headers = {
            Authorization = "Bearer " .. provider.key,
            ["Content-Type"] = "application/json"
        }
    end

    req_counter = req_counter + 1
    local req_id = tostring(os.time()) .. "_" .. tostring(req_counter)
    local timeout = ai_llm_get_timeout()

    logs:write("info",
        string.format("[services/ai/llm/start.lua] Подготовлен запрос к провайдеру. провайдер: %s, модель: %s, байт промта: %d",
            tostring(provider.name), tostring(model_slug), #body_json))

    return {
        id = req_id,
        opts = {
            url = provider.url,
            method = "POST",
            headers = headers,
            body = body_json,
            timeout_ms = timeout * 1000,
            max_body_bytes = constants.max_body_bytes
        },
        started_at = os.time(),
        timeout = timeout
    }
end

return start