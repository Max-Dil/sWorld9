-- main/services/liders/board/is_id.lua
local is_id = function (v)
    return type(v) == "number" and v >= 1 and v % 1 == 0
end

return is_id