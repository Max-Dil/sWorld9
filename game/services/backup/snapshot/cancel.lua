-- game/services/backup/snapshot/cancel.lua
local logs = require("luhtp.logs")
local state = require("services.backup.snapshot.state")
local sqlite_backup = require("db.sqlite.backup")

local format = string.format
local os_remove = os.remove
local pcall = pcall

local cancel = function ()
    if not state.active then
        return true
    end

    local path = state.path
    local tmp_path = state.tmp_path

    if state.handle then
        pcall(sqlite_backup.finish, state.handle)
    end

    sqlite_backup.close(state.dest)
    sqlite_backup.close(state.source)

    state.active = false
    state.handle = nil
    state.source = nil
    state.dest = nil
    state.tmp_path = nil
    state.path = nil
    state.started_at = 0
    state.pages = 0
    state.pages_done = 0
    state.retries = 0

    if tmp_path then
        os_remove(tmp_path)
    end

    logs:write("warning",
        format("[services/backup/snapshot/cancel.lua] Снимок базы отменён. путь: %s",
            tostring(path)))

    return true
end

return cancel