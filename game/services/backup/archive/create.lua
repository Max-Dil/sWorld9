-- game/services/backup/archive/create.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local util = require("luhtp.util")
local json = require("cjson")
local constants = require("services.backup.constants")
local snapshot_latest = require("services.backup.snapshot.latest")
local archive_prune = require("services.backup.archive.prune")
local zip = require("libs.zip")

local format = string.format
local type = type
local os_time = os.time
local os_rename = os.rename
local os_remove = os.remove
local io_popen = io.popen

local create = function ()
    local snapshot, snap_err = snapshot_latest()

    if not snapshot then
        logs:write("warning",
            format("[services/backup/archive/create.lua] Нет готового снимка базы для архива. код: %s",
                tostring(snap_err)))
        return nil, snap_err
    end

    local archive_path = (snapshot.path:gsub("%.db$", ".zip"))

    if archive_path == snapshot.path then
        logs:write("error",
            format("[services/backup/archive/create.lua] Не удалось построить путь архива. снимок: %s",
                snapshot.path))
        return nil, "backup.archive_path_invalid"
    end

    if util.file_exists(archive_path) then
        return archive_path
    end

    local data_dir = config.get("BACKUP_DATA_DIR")

    if type(data_dir) ~= "string" or data_dir == "" then
        data_dir = constants.DATA_DIR_DEFAULT
    end

    if not data_dir:match(constants.PATH_PATTERN) then
        logs:write("error",
            format("[services/backup/archive/create.lua] Не валидный путь каталога данных. путь: %s",
                tostring(data_dir)))
        return nil, "backup.dir_invalid"
    end

    local db_path = config.get("SQLITE_DB_PATH")

    if type(db_path) ~= "string" or db_path == "" then
        db_path = data_dir .. "/" .. constants.DB_NAME
    end

    local dir = config.get("BACKUP_DIR")

    if type(dir) ~= "string" or dir == "" then
        dir = constants.DIR_DEFAULT
    end

    local entries = {}
    local total = 1

    entries[total] = {path = snapshot.path, name = constants.DB_NAME}

    local command = format("find %q -type f ! -path %q ! -path %q ! -path %q ! -path %q 2>/dev/null",
        data_dir, dir .. "/*", db_path, db_path .. "-wal", db_path .. "-shm")
    local handle = io_popen(command)

    if not handle then
        logs:write("error",
            format("[services/backup/archive/create.lua] Не удалось прочитать каталог данных. путь: %s",
                data_dir))
        return nil, "backup.dir_unavailable"
    end

    for line in handle:lines() do
        if #line > #data_dir + 1 then
            total = total + 1
            entries[total] = {path = line, name = constants.DATA_PREFIX .. line:sub(#data_dir + 2)}
        end
    end

    handle:close()

    total = total + 1
    entries[total] = {
        name = constants.META_NAME,
        data = json.encode({
            snapshot = snapshot.name,
            server_id = snapshot.server_id,
            created_at = snapshot.created_at,
            archived_at = os_time(),
            files = total - 1
        })
    }

    local part_path = archive_path .. ".part"

    os_remove(part_path)

    local size, zip_err = zip.create(part_path, entries)

    if not size then
        os_remove(part_path)
        return nil, zip_err
    end

    local renamed = os_rename(part_path, archive_path)

    if not renamed then
        os_remove(part_path)
        logs:write("error",
            format("[services/backup/archive/create.lua] Не удалось переименовать архив. откуда: %s, куда: %s",
                part_path, archive_path))
        return nil, "backup.archive_rename_failed"
    end

    local pruned, prune_err = archive_prune()

    if not pruned then
        logs:write("error",
            format("[services/backup/archive/create.lua] Ошибка ротации архивов. код: %s",
                tostring(prune_err)))
    end

    logs:write("info",
        format("[services/backup/archive/create.lua] Архив бекапа собран. путь: %s, файлов: %d, размер: %d",
            archive_path, total, size))

    return archive_path
end

return create