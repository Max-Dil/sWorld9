-- game/services/backup/snapshot/state.lua
local exports = {
    active = false,
    handle = nil,
    source = nil,
    dest = nil,
    tmp_path = nil,
    path = nil,
    started_at = 0,
    pages = 0,
    pages_done = 0,
    retries = 0
}

return exports