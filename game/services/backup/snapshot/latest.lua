-- game/services/backup/snapshot/latest.lua
local list = require("services.backup.snapshot.list")

local latest = function ()
    local items, err = list()

    if not items then
        return nil, err
    end

    local newest = items[1]

    if not newest then
        return nil, "backup.snapshot_not_found"
    end

    return newest
end

return latest