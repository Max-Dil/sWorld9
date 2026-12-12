-- game/services/telegram/text_length.lua
local text_length = function (text)
    local length = 0

    for i = 1, #text do
        local byte = text:byte(i)

        if byte < 0x80 or byte >= 0xC0 then
            length = length + 1
        end
    end

    return length
end

return text_length