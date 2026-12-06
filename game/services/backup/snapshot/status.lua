-- game/services/backup/snapshot/status.lua
local state = require("services.backup.snapshot.state")

local status = function ()
    local percent = 0

    if state.active and state.pages > 0 then
        percent = math.floor(state.pages_done * 100 / state.pages)

        if percent > 100 then
            percent = 100
        end
    end

    return {
        active = state.active,
        pages = state.pages,
        pages_done = state.pages_done,
        percent = percent,
        started_at = state.started_at,
        path = state.path,
        retries = state.retries
    }
end

return status