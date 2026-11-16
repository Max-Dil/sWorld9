-- game/tasks/lib/state.lua
local logs = require("luhtp.logs")

local read = function (path)
    local file = io.open(path, "r")
    if not file then
        return nil, false
    end

    local content = file:read("*a")
    file:close()

    return tonumber(content), true
end

local write = function (path, value, scope)
    local file = io.open(path, "w")
    if not file then
        logs:write("error", string.format(
            "[%s] Не удалось открыть файл состояния на запись. path: %s",
                tostring(scope), tostring(path)))
        return
    end

    file:write(tostring(value))
    file:close()

    logs:write("info", string.format(
        "[%s] Состояние сохранено. path: %s, значение: %d",
            tostring(scope), tostring(path), value))
end

local exports = {}

exports.read = read
exports.write = write

return exports