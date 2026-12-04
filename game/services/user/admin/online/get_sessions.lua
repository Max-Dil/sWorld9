-- game/services/user/admin/online/get_sessions.lua
local state = require("services.user.admin.online.state")

local get_sessions = function ()
    return state.sessions
end

return get_sessions