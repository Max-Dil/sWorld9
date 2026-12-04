-- game/services/clans/maintenance/set_next.lua
local state = require("services.clans.maintenance.state")

local set_next = function (deadline)
    if type(deadline) ~= "number" or deadline % 1 ~= 0 or deadline < 0 then
        return
    end

    state.next_time = deadline
end

return set_next