-- game/services/user/admin/online/count.lua
local state = require("services.user.admin.online.state")

local online_count = function ()
    return state.online_count
end

return online_count