-- main/libs/parse_id.lua
local MAX_ID = 1000000

local parse_id = function (value)
    local n = tonumber(value)

    if n and n >= 1 and n % 1 == 0 and n <= MAX_ID then
        return n
    end

    return nil
end

return parse_id