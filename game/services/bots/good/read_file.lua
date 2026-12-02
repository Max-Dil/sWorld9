-- game/services/bots/good/read_file.lua
local logs = require("luhtp.logs")
local fs = require("lunet.fs")

local read_file = function (path)
    if type(path) ~= "string" or #path == 0 then
        logs:write("warning",
            string.format("[services/bots/good/read_file.lua] Некорректный путь к файлу лога. path: %s, тип: %s",
                tostring(path), type(path)))
        return nil, "bots.log_read_failed"
    end

    local stat = fs.stat(path)

    if not stat then
        return ""
    end

    local fd, open_err = fs.open(path, "r")

    if not fd then
        logs:write("error",
            string.format("[services/bots/good/read_file.lua] Не удалось открыть файл лога действий. path: %s, ошибка: %s",
                path, tostring(open_err)))
        return nil, "bots.log_read_failed"
    end

    local size = type(stat.size) == "number" and stat.size or 0
    local data = ""

    if size > 0 then
        local read_ok, chunk = pcall(fs.read, fd, size)

        if read_ok and type(chunk) == "string" then
            data = chunk
        else
            fs.close(fd)
            logs:write("error",
                string.format("[services/bots/good/read_file.lua] Не удалось прочитать файл лога действий. path: %s, размер: %d, ошибка: %s",
                    path, size, tostring(chunk)))
            return nil, "bots.log_read_failed"
        end
    end

    fs.close(fd)

    return data
end

return read_file