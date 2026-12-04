-- game/services/user/admin/scripts/is_id.lua
local is_id = function (id)
    return type(id) == "string"
        and #id > 0
        and #id <= 64
        and id:match("^[%w%-]+$") ~= nil
end

return is_id