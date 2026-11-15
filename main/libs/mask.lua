-- main/libs/mask.lua
local VISIBLE_CHARS = 8

local mask = function (secret)
    if type(secret) ~= "string" or #secret == 0 then
        return "?"
    end

    if #secret <= VISIBLE_CHARS then
        return "***"
    end

    return string.sub(secret, 1, VISIBLE_CHARS) .. "***"
end

return mask