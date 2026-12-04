-- game/services/clans/maintenance/next.lua
local state = require("services.clans.maintenance.state")

local maintenance_next = function ()
    return state.next_time
end

return maintenance_next