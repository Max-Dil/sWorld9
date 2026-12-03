-- main/services/liders/report/is_count.lua
local is_count = function (v)
    return type(v) == "number" and v >= 0 and v % 1 == 0
end

return is_count