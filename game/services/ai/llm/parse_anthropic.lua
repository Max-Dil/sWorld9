-- game/services/ai/llm/parse_anthropic.lua
local logs = require("luhtp.logs")

local parse_anthropic = function (data)
    if type(data) ~= "table" then
        logs:write("warning", "[services/ai/llm/parse_anthropic.lua] Некорректные данные ответа Anthropic")
        return nil, "ai.parse_failed"
    end

    if data.type == "error" then
        local message = type(data.error) == "table" and data.error.message or nil
        if type(message) ~= "string" or message == "" then
            message = "ai.provider_error"
        end
        logs:write("warning",
            string.format("[services/ai/llm/parse_anthropic.lua] Ошибка в ответе провайдера Anthropic. ошибка: %s",
                tostring(message)))
        return nil, message
    end

    local content = data.content

    if type(content) ~= "table" then
        logs:write("warning", "[services/ai/llm/parse_anthropic.lua] Отсутствует поле content в ответе Anthropic")
        return nil, "ai.parse_failed"
    end

    local first_text = nil
    local parts = nil

    for i = 1, #content do
        local block = content[i]

        if type(block) == "table" and block.type == "text" and type(block.text) == "string" then
            if not first_text then
                first_text = block.text
            elseif not parts then
                parts = { first_text, block.text }
            else
                parts[#parts + 1] = block.text
            end
        end
    end

    if parts then
        return table.concat(parts)
    end

    return first_text or ""
end

return parse_anthropic