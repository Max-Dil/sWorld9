-- game/services/bots/runner/call_llm.lua
local logs = require("luhtp.logs")
local ai_llm_start = require("services.ai.llm.start")
local ai_llm_execute = require("services.ai.llm.execute")
local ai_llm_parse = require("services.ai.llm.parse")

local call_llm = function (provider, slug, system, messages, thinking)
    if type(provider) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] provider должен быть таблицей. Тип: %s",
                type(provider)))
        return nil, "bots.provider_missing"
    end

    if type(slug) ~= "string" or slug == "" then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] slug должен быть непустой строкой. slug: %s, Тип: %s",
                tostring(slug), type(slug)))
        return nil, "ai.model_invalid"
    end

    if type(system) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] system должен быть строкой. Тип: %s",
                type(system)))
        return nil, "ai.system_invalid"
    end

    if type(messages) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] messages должен быть таблицей. Тип: %s",
                type(messages)))
        return nil, "ai.messages_invalid"
    end

    local input_bytes = #system

    for i = 1, #messages do
        local content = messages[i].content

        if type(content) == "string" then
            input_bytes = input_bytes + #content
        end
    end

    local ok_start, req, start_err = pcall(ai_llm_start, provider, slug, system, messages, thinking)

    if not ok_start then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Краш запуска запроса к модели. модель: %s, ошибка: %s",
                slug, tostring(req)))
        return nil, "ai.request_failed"
    end

    if not req then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Не удалось создать запрос к модели. модель: %s, ошибка: %s",
                slug, tostring(start_err)))
        return nil, start_err or "ai.request_failed"
    end

    local ok_exec, res, http_err = pcall(ai_llm_execute, req)

    if not ok_exec then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Краш выполнения запроса к модели. модель: %s, ошибка: %s",
                slug, tostring(res)))
        return nil, "ai.request_failed"
    end

    if not res then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Ошибка HTTP-запроса к модели. модель: %s, ошибка: %s",
                slug, tostring(http_err)))
        return nil, http_err or "ai.request_failed"
    end

    if type(res.status) ~= "number" or res.status >= 400 then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] Модель вернула ошибку. модель: %s, статус: %s",
                slug, tostring(res.status)))
        return nil, "ai.provider_error"
    end

    local ok_parse, text, parse_err = pcall(ai_llm_parse, provider.parser, res.status, res.body)

    if not ok_parse then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Краш разбора ответа модели. модель: %s, ошибка: %s",
                slug, tostring(text)))
        return nil, "ai.parse_failed"
    end

    if not text then
        logs:write("error",
            string.format("[services/bots/runner/call_llm.lua] Не удалось разобрать ответ модели. модель: %s, ошибка: %s",
                slug, tostring(parse_err)))
        return nil, parse_err or "ai.parse_failed"
    end

    if type(text) ~= "string" or text == "" then
        logs:write("warning",
            string.format("[services/bots/runner/call_llm.lua] Модель вернула пустой ответ. модель: %s",
                slug))
        return nil, "ai.empty_response"
    end

    return text, input_bytes
end

return call_llm