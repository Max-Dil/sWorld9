-- game/services/backup/snapshot/step.lua
local logs = require("luhtp.logs")
local constants = require("services.backup.constants")
local state = require("services.backup.snapshot.state")
local sqlite_backup = require("db.sqlite.backup")

local format = string.format
local type = type
local os_time = os.time
local os_rename = os.rename
local os_remove = os.remove
local io_open = io.open

local step = function (pages)
    if not state.active then
        return nil, "backup.not_running"
    end

    if type(pages) ~= "number" or pages % 1 ~= 0 or pages < 1 or pages > constants.PAGE_STEP_MAX then
        pages = constants.PAGE_STEP_DEFAULT
    end

    local code, step_err = sqlite_backup.step(state.handle, pages)

    if code == nil then
        return nil, step_err
    end

    local total = sqlite_backup.pagecount(state.handle)

    if total > 0 then
        state.pages = total
    end

    local left = sqlite_backup.remaining(state.handle)

    if state.pages > 0 and left >= 0 and left <= state.pages then
        state.pages_done = state.pages - left
    end

    if code == sqlite_backup.DONE then
        local tmp_path = state.tmp_path
        local path = state.path
        local pages_total = state.pages
        local started_at = state.started_at

        local finish_code, finish_err = sqlite_backup.finish(state.handle)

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

        if not finish_code or finish_code ~= sqlite_backup.OK then
            os_remove(tmp_path)
            logs:write("error",
                format("[services/backup/snapshot/step.lua] Снимок базы не завершён. код: %s, ошибка: %s",
                    tostring(finish_code), tostring(finish_err)))
            return nil, "backup.finish_failed"
        end

        local renamed = os_rename(tmp_path, path)

        if not renamed then
            os_remove(tmp_path)
            logs:write("error",
                format("[services/backup/snapshot/step.lua] Не удалось переименовать снимок базы. откуда: %s, куда: %s",
                    tmp_path, path))
            return nil, "backup.rename_failed"
        end

        local size = 0
        local file = io_open(path, "rb")

        if file then
            size = file:seek("end") or 0
            file:close()
        end

        logs:write("info",
            format("[services/backup/snapshot/step.lua] Снимок базы готов. путь: %s, страниц: %d, размер: %d, время: %d сек",
                path, pages_total, size, os_time() - started_at))

        return true
    end

    if code == sqlite_backup.OK then
        state.retries = 0
        return false
    end

    if code == sqlite_backup.BUSY or code == sqlite_backup.LOCKED then
        state.retries = state.retries + 1

        if state.retries <= constants.RETRIES_MAX then
            return false
        end
    end

    logs:write("error",
        format("[services/backup/snapshot/step.lua] Ошибка шага снимка базы. код: %s, путь: %s",
            tostring(code), tostring(state.path)))

    return nil, "backup.step_failed"
end

return step