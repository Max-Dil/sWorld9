-- game/services/user/admin/online/is_valid_id.lua
local is_valid_id = function (user_id)
    return type(user_id) == "number" and user_id % 1 == 0
end

return is_valid_id