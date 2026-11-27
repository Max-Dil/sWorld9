-- game/libs/utf8.lua
local exports = {}

local seq_len = function (b)
    if b < 0x80 then
        return 1
    elseif b < 0xC0 then
        return 0
    elseif b < 0xE0 then
        return 2
    elseif b < 0xF0 then
        return 3
    elseif b < 0xF8 then
        return 4
    end
    return 1
end

exports.cut = function (s, max)
    if type(s) ~= "string" or #s <= max then
        return s
    end

    local cut = max

    while cut > 1 and s:byte(cut) >= 0x80 and s:byte(cut) < 0xC0 do
        cut = cut - 1
    end

    local len = seq_len(s:byte(cut))

    if cut + len - 1 > max then
        return s:sub(1, cut - 1)
    end

    return s:sub(1, max)
end

return exports
