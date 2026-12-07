-- game/services/studio/audio/quote.lua
local quote = function (value)
    local text = tostring(value)
    text = text:gsub("'", "'\\''")
    return "'" .. text .. "'"
end

return quote