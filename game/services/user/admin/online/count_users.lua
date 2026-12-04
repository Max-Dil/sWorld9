-- game/services/user/admin/online/count_users.lua
local state = require("services.user.admin.online.state")

local count_users = function ()
    return state.users_count
end

return count_users