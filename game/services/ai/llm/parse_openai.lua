-- game/services/ai/llm/parse_openai.lua
local logs = require("luhtp.logs")

local parse_openai = function (data)
    if type(data) ~= "table" then
        logs:write("warning", "[services/ai/llm/parse_openai.lua] Некорректные данные ответа OpenAI")
        return nil, "ai.parse_failed"
    end

    if type(data.error) == "table" then
        local message = data.error.message
        if type(message) ~= "string" or message == "" then
            message = "ai.provider_error"
        end
        logs:write("warning",
            string.format("[services/ai/llm/parse_openai.lua] Ошибка в ответе провайдера OpenAI. ошибка: %s",
                tostring(message)))
        return nil, message
    end

    local choices = data.choices

    if type(choices) ~= "table" or type(choices[1]) ~= "table" then
        logs:write("warning", "[services/ai/llm/parse_openai.lua] Отсутствует поле choices в ответе OpenAI")
        return nil, "ai.parse_failed"
    end

    local message = choices[1].message

    if type(message) ~= "table" or type(message.content) ~= "string" then
        logs:write("warning", "[services/ai/llm/parse_openai.lua] Отсутствует текстовое содержимое в ответе OpenAI")
        return nil, "ai.parse_failed"
    end

    return message.content
end

return parse_openai