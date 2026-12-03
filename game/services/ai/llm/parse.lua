-- game/services/ai/llm/parse.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local ai_llm_parse_anthropic = require("services.ai.llm.parse_anthropic")
local ai_llm_parse_openai = require("services.ai.llm.parse_openai")

local parse = function (parser, status, body)
    if type(status) ~= "number" or status >= 400 then
        logs:write("warning",
            string.format("[services/ai/llm/parse.lua] Некорректный HTTP статус ответа провайдера. статус: %s",
                tostring(status)))
        return nil, "ai.provider_error"
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", "[services/ai/llm/parse.lua] Пустое тело ответа провайдера")
        return nil, "ai.empty_response"
    end

    local ok, data = pcall(cjson.decode, body)

    if not ok or type(data) ~= "table" then
        logs:write("error",
            string.format("[services/ai/llm/parse.lua] Ошибка декодирования JSON ответа провайдера. ошибка: %s",
                tostring(data)))
        return nil, "ai.parse_failed"
    end

    if parser == "anthropic" then
        return ai_llm_parse_anthropic(data)
    end

    return ai_llm_parse_openai(data)
end

return parse