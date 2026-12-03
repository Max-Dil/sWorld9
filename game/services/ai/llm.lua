-- game/services/ai/llm.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local cjson = require("cjson")
local httpc = require("httpc")
local states_limit = require("states.ai.limit")
local ai_limiter_acquire = require("services.ai.limiter.acquire")
local ai_limiter_release = require("services.ai.limiter.release")

local req_counter = 0

local thinking_valid = { low = true, medium = true, high = true }
local thinking_budgets = { low = 2048, medium = 8192, high = 16384 }

local next_req_id = function ()
    req_counter = req_counter + 1
    return tostring(os.time()) .. "_" .. tostring(req_counter)
end

local timeout_sec = function ()
    local value = config.get_number("AI_REQUEST_TIMEOUT") or 120

    if type(value) ~= "number" or value < 5 or value > 600 then
        return 120
    end

    return value
end

local auth_headers = function (parser, key)
    if parser == "anthropic" then
        return {
            ["x-api-key"] = key,
            ["anthropic-version"] = "2023-06-01"
        }
    end

    return { Authorization = "Bearer " .. key }
end

local build_body = function (provider, model_slug, system, messages, thinking)
    local max_tokens = states_limit.max_tokens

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

        local budget = thinking_budgets[thinking]

        if budget then
            body.thinking = { type = "enabled", budget_tokens = budget }

            if max_tokens <= budget then
                body.max_tokens = budget + 4096
            end
        end
    else
        local with_system = {}
        with_system[1] = { role = "system", content = system }

        for i = 1, #messages do
            with_system[i + 1] = messages[i]
        end

        body.messages = with_system

        if thinking_valid[thinking] then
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
        logs:write("error", string.format(
            "[services/ai/llm.lua] Не удалось закодировать тело запроса. модель: %s, ошибка: %s",
                tostring(model_slug), tostring(encoded)))
        return nil, "ai.request_failed"
    end

    return encoded
end

local start = function (provider, model_slug, system, messages, thinking)
    if type(provider) ~= "table" or type(provider.url) ~= "string" or provider.url == ""
        or type(provider.key) ~= "string" then
        logs:write("warning",
            "[services/ai/llm.lua] Некорректная конфигурация провайдера")
        return nil, "ai.provider_invalid"
    end

    if not provider.url:match("^https?://") then
        logs:write("warning", string.format(
            "[services/ai/llm.lua] Некорректный URL провайдера. url: %s", tostring(provider.url)))
        return nil, "ai.provider_invalid"
    end

    if type(messages) ~= "table" or #messages == 0 then
        logs:write("warning",
            "[services/ai/llm.lua] Пустой список сообщений для запроса")
        return nil, "ai.request_failed"
    end

    local body_json, body_err = build_body(provider, model_slug, system, messages, thinking)

    if not body_json then
        return nil, body_err
    end

    local headers = auth_headers(provider.parser, provider.key)
    headers["Content-Type"] = "application/json"

    logs:write("info", string.format(
        "[services/ai/llm.lua] Подготовлен запрос к провайдеру. провайдер: %s, модель: %s, байт промта: %d",
            tostring(provider.name), tostring(model_slug), #body_json))

    return {
        id = next_req_id(),
        opts = {
            url = provider.url,
            method = "POST",
            headers = headers,
            body = body_json,
            timeout_ms = timeout_sec() * 1000,
            max_body_bytes = 4194304
        },
        started_at = os.time(),
        timeout = timeout_sec()
    }
end

local execute = function (req)
    if type(req) ~= "table" or type(req.opts) ~= "table" then
        logs:write("error",
            "[services/ai/llm.lua] Некорректный запрос к провайдеру")
        return nil, "ai.request_failed"
    end

    local slot, slot_err = ai_limiter_acquire()

    if not slot then
        logs:write("error", string.format(
            "[services/ai/llm.lua] Не удалось получить слот в очереди. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(slot_err)))
        return nil, slot_err or "ai.request_failed"
    end

    local ok, res, err = pcall(httpc.request, req.opts)

    ai_limiter_release()

    if not ok then
        logs:write("error", string.format(
            "[services/ai/llm.lua] Исключение при запросе к провайдеру. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(res)))
        return nil, "ai.request_failed"
    end

    if not res then
        logs:write("error", string.format(
            "[services/ai/llm.lua] Запрос к провайдеру не выполнен. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(err)))
        return nil, "ai.request_failed"
    end

    if type(res.status) ~= "number" or res.status >= 400 then
        local snippet = type(res.body) == "string" and string.sub(res.body, 1, 300) or ""
        logs:write("error", string.format(
            "[services/ai/llm.lua] Провайдер вернул ошибку. req_id: %s, статус: %s, ответ: %s",
                tostring(req.id), tostring(res.status), snippet))
    else
        logs:write("info", string.format(
            "[services/ai/llm.lua] Ответ провайдера получен. req_id: %s, статус: %d, байт: %d",
                tostring(req.id), res.status, type(res.body) == "string" and #res.body or 0))
    end

    return res
end

local parse_openai = function (data)
    if type(data.error) == "table" then
        local message = data.error.message
        if type(message) ~= "string" or message == "" then
            message = "ai.provider_error"
        end
        return nil, message
    end

    local choices = data.choices

    if type(choices) ~= "table" or type(choices[1]) ~= "table" then
        return nil, "ai.parse_failed"
    end

    local message = choices[1].message

    if type(message) ~= "table" or type(message.content) ~= "string" then
        return nil, "ai.parse_failed"
    end

    return message.content
end

local parse_anthropic = function (data)
    if data.type == "error" then
        local message = data.error and data.error.message
        if type(message) ~= "string" or message == "" then
            message = "ai.provider_error"
        end
        return nil, message
    end

    local content = data.content

    if type(content) ~= "table" then
        return nil, "ai.parse_failed"
    end

    local parts = {}

    for i = 1, #content do
        local block = content[i]

        if type(block) == "table" and block.type == "text" and type(block.text) == "string" then
            parts[#parts + 1] = block.text
        end
    end

    return table.concat(parts)
end

local parse = function (parser, status, body)
    if type(status) ~= "number" or status >= 400 then
        return nil, "ai.provider_error"
    end

    if type(body) ~= "string" or body == "" then
        return nil, "ai.empty_response"
    end

    local ok, data = pcall(cjson.decode, body)

    if not ok or type(data) ~= "table" then
        return nil, "ai.parse_failed"
    end

    if parser == "anthropic" then
        return parse_anthropic(data)
    end

    return parse_openai(data)
end

local exports = {}

exports.start = start
exports.execute = execute
exports.parse = parse

return exports