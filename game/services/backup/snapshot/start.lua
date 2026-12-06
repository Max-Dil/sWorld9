-- game/services/backup/snapshot/start.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.backup.constants")
local state = require("services.backup.snapshot.state")
local sqlite_backup = require("db.sqlite.backup")

local format = string.format
local type = type
local os_time = os.time
local os_date = os.date
local os_remove = os.remove
local pcall = pcall

local start = function ()
    if state.active then
        logs:write("warning",
            format("[services/backup/snapshot/start.lua] Снимок базы уже выполняется. путь: %s",
                tostring(state.path)))
        return nil, "backup.already_running"
    end

    local db_path = config.get("SQLITE_DB_PATH")

    if type(db_path) ~= "string" or db_path == "" then
        logs:write("error",
            "[services/backup/snapshot/start.lua] Не задан SQLITE_DB_PATH, снимок невозможен")
        return nil, "backup.db_path_not_set"
    end

    local dir = config.get("BACKUP_DIR")

    if type(dir) ~= "string" or dir == "" then
        dir = constants.DIR_DEFAULT
    end

    if not dir:match(constants.PATH_PATTERN) then
        logs:write("error",
            format("[services/backup/snapshot/start.lua] Не валидный путь каталога снимков. путь: %s",
                tostring(dir)))
        return nil, "backup.dir_invalid"
    end

    local server_id = config.get_number("SERVER_ID")

    if not server_id or server_id % 1 ~= 0 or server_id < 1 then
        server_id = constants.SERVER_ID_DEFAULT
    end

    pcall(os.execute, "mkdir -p '" .. dir .. "'")

    local now = os_time()
    local name = format("%s-%d-%s.db", constants.PREFIX, server_id, os_date("%Y%m%d-%H%M%S", now))
    local path = dir .. "/" .. name
    local tmp_path = path .. ".part"

    os_remove(tmp_path)

    local source, source_err = sqlite_backup.open(db_path)

    if not source then
        return nil, source_err
    end

    local dest, dest_err = sqlite_backup.open(tmp_path)

    if not dest then
        sqlite_backup.close(source)
        return nil, dest_err
    end

    local handle, begin_err = sqlite_backup.begin(dest, source)

    if not handle then
        sqlite_backup.close(dest)
        sqlite_backup.close(source)
        os_remove(tmp_path)
        return nil, begin_err
    end

    state.active = true
    state.handle = handle
    state.source = source
    state.dest = dest
    state.tmp_path = tmp_path
    state.path = path
    state.started_at = now
    state.pages = 0
    state.pages_done = 0
    state.retries = 0

    logs:write("info",
        format("[services/backup/snapshot/start.lua] Начат постраничный снимок базы. путь: %s, база: %s",
            path, db_path))

    return true
end

return start