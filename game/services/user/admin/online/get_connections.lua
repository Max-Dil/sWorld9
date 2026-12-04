-- game/services/user/admin/online/get_connections.lua
local logs = require("luhtp.logs")
local state = require("services.user.admin.online.state")
local is_valid_id = require("services.user.admin.online.is_valid_id")

local get_connections = function (user_id)
    if not is_valid_id(user_id) then
        logs:write("warning", string.format(
            "[services/user/admin/online/get_connections.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    return state.by_user[user_id]
end

return get_connections