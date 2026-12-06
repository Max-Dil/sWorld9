-- game/services/backup/snapshot/list.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.backup.constants")

local format = string.format
local type = type
local tonumber = tonumber
local io_popen = io.popen
local os_time = os.time
local t_sort = table.sort

local list = function ()
    local dir = config.get("BACKUP_DIR")

    if type(dir) ~= "string" or dir == "" then
        dir = constants.DIR_DEFAULT
    end

    if not dir:match(constants.PATH_PATTERN) then
        logs:write("error",
            format("[services/backup/snapshot/list.lua] Не валидный путь каталога снимков. путь: %s",
                tostring(dir)))
        return nil, "backup.dir_invalid"
    end

    local handle = io_popen(format("ls -1 %q 2>/dev/null", dir))

    if not handle then
        logs:write("error",
            format("[services/backup/snapshot/list.lua] Не удалось прочитать каталог снимков. путь: %s",
                dir))
        return nil, "backup.dir_unavailable"
    end

    local items = {}
    local count = 0

    for name in handle:lines() do
        local server_id, date_part, time_part = name:match(constants.NAME_PATTERN)

        if server_id then
            local created_at = os_time({
                year = tonumber(date_part:sub(1, 4)),
                month = tonumber(date_part:sub(5, 6)),
                day = tonumber(date_part:sub(7, 8)),
                hour = tonumber(time_part:sub(1, 2)),
                min = tonumber(time_part:sub(3, 4)),
                sec = tonumber(time_part:sub(5, 6))
            })

            count = count + 1
            items[count] = {
                name = name,
                path = dir .. "/" .. name,
                server_id = tonumber(server_id),
                created_at = created_at or 0
            }
        end
    end

    handle:close()

    t_sort(items, function (a, b)
        if a.created_at == b.created_at then
            return a.name > b.name
        end

        return a.created_at > b.created_at
    end)

    return items
end

return list