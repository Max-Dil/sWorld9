-- game/services/backup/snapshot/prune.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.backup.constants")
local list = require("services.backup.snapshot.list")

local format = string.format
local type = type
local os_remove = os.remove
local io_popen = io.popen

local prune = function ()
    local items, err = list()

    if not items then
        return nil, err
    end

    local keep = config.get_number("BACKUP_KEEP")

    if not keep or keep % 1 ~= 0 or keep < 1 then
        keep = constants.KEEP_DEFAULT
    end

    local deleted = 0

    for i = keep + 1, #items do
        local item = items[i]

        if os_remove(item.path) then
            deleted = deleted + 1
        else
            logs:write("warning",
                format("[services/backup/snapshot/prune.lua] Не удалось удалить старый снимок. путь: %s",
                    item.path))
        end

        os_remove((item.path:gsub("%.db$", ".zip")))
    end

    local dir = config.get("BACKUP_DIR")

    if type(dir) ~= "string" or dir == "" then
        dir = constants.DIR_DEFAULT
    end

    local handle = io_popen(format("ls -1 %q 2>/dev/null", dir))

    if handle then
        for name in handle:lines() do
            if name:match(constants.PART_PATTERN) then
                os_remove(dir .. "/" .. name)
            end
        end

        handle:close()
    end

    if deleted > 0 then
        logs:write("info",
            format("[services/backup/snapshot/prune.lua] Ротация снимков выполнена. удалено: %d, храним: %d",
                deleted, keep))
    end

    return deleted
end

return prune