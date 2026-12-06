-- game/services/backup/archive/prune.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.backup.constants")

local format = string.format
local type = type
local io_popen = io.popen
local os_remove = os.remove
local t_sort = table.sort

local prune = function ()
    local dir = config.get("BACKUP_DIR")

    if type(dir) ~= "string" or dir == "" then
        dir = constants.DIR_DEFAULT
    end

    if not dir:match(constants.PATH_PATTERN) then
        logs:write("error",
            format("[services/backup/archive/prune.lua] Не валидный путь каталога архивов. путь: %s",
                tostring(dir)))
        return nil, "backup.dir_invalid"
    end

    local keep = config.get_number("BACKUP_ARCHIVE_KEEP")

    if not keep or keep % 1 ~= 0 or keep < 1 then
        keep = constants.ARCHIVE_KEEP_DEFAULT
    end

    local handle = io_popen(format("ls -1 %q 2>/dev/null", dir))

    if not handle then
        logs:write("error",
            format("[services/backup/archive/prune.lua] Не удалось прочитать каталог архивов. путь: %s",
                dir))
        return nil, "backup.dir_unavailable"
    end

    local names = {}
    local count = 0

    for name in handle:lines() do
        if name:match(constants.ARCHIVE_PATTERN) then
            count = count + 1
            names[count] = name
        end
    end

    handle:close()

    t_sort(names, function (a, b)
        return a > b
    end)

    local deleted = 0

    for i = keep + 1, #names do
        local path = dir .. "/" .. names[i]

        if os_remove(path) then
            deleted = deleted + 1
        else
            logs:write("warning",
                format("[services/backup/archive/prune.lua] Не удалось удалить старый архив. путь: %s",
                    path))
        end
    end

    if deleted > 0 then
        logs:write("info",
            format("[services/backup/archive/prune.lua] Ротация архивов выполнена. удалено: %d, храним: %d",
                deleted, keep))
    end

    return deleted
end

return prune