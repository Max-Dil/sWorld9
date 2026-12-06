-- game/db/sqlite/backup.lua
local lsqlite3 = require("lsqlite3")
local logs = require("luhtp.logs")

local format = string.format
local type = type

local open = function (path)
    if type(path) ~= "string" or path == "" then
        logs:write("warning", "[db/sqlite/backup.lua] Не валидный путь базы для снимка")
        return nil, "backup.db_path_invalid"
    end

    local db, err = lsqlite3.open(path)

    if not db then
        logs:write("error",
            format("[db/sqlite/backup.lua] Не удалось открыть базу для снимка. путь: %s, ошибка: %s",
                tostring(path), tostring(err)))
        return nil, "backup.db_open_failed"
    end

    pcall(db.busy_timeout, db, 5000)

    return db
end

local begin = function (dest, source)
    if type(lsqlite3.backup_init) ~= "function" then
        logs:write("error",
            "[db/sqlite/backup.lua] Модуль lsqlite3 не поддерживает постраничный бекап")
        return nil, "backup.api_unavailable"
    end

    local ok, handle, err = pcall(lsqlite3.backup_init, dest, "main", source, "main")

    if not ok or not handle then
        logs:write("error",
            format("[db/sqlite/backup.lua] Не удалось начать постраничный бекап. ошибка: %s",
                tostring(ok and err or handle)))
        return nil, "backup.begin_failed"
    end

    return handle
end

local step = function (handle, pages)
    if not handle then
        return nil, "backup.handle_invalid"
    end

    local ok, code = pcall(handle.step, handle, pages)

    if not ok then
        logs:write("error",
            format("[db/sqlite/backup.lua] Ошибка шага постраничного бекапа. ошибка: %s",
                tostring(code)))
        return nil, "backup.step_failed"
    end

    return code
end

local pagecount = function (handle)
    if not handle then
        return 0
    end

    local ok, count = pcall(handle.pagecount, handle)

    if not ok or type(count) ~= "number" then
        return 0
    end

    return count
end

local remaining = function (handle)
    if not handle then
        return 0
    end

    local ok, count = pcall(handle.remaining, handle)

    if not ok or type(count) ~= "number" then
        return 0
    end

    return count
end

local finish = function (handle)
    if not handle then
        return nil, "backup.handle_invalid"
    end

    local ok, code = pcall(handle.finish, handle)

    if not ok then
        logs:write("error",
            format("[db/sqlite/backup.lua] Ошибка завершения постраничного бекапа. ошибка: %s",
                tostring(code)))
        return nil, "backup.finish_failed"
    end

    return code
end

local close = function (db)
    if not db then
        return
    end

    pcall(db.close, db)
end

local exports = {}

exports.open = open
exports.begin = begin
exports.step = step
exports.pagecount = pagecount
exports.remaining = remaining
exports.finish = finish
exports.close = close
exports.OK = lsqlite3.OK
exports.DONE = lsqlite3.DONE
exports.BUSY = lsqlite3.BUSY
exports.LOCKED = lsqlite3.LOCKED

return exports