-- game/services/studio/is_id.lua
local is_id = function (id)
    return type(id) == "number" and id % 1 == 0 and id >= 1 and id <= 2147483647
end

return is_id