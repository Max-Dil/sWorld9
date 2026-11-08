-- game/services/grid/lock/unlock.lua
local logs = require("luhtp.logs")
local set_key = require("services.grid.set_key")

local unlock = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/lock/unlock.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/lock/unlock.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local ok, err = set_key(x, y, "is_active = ?", 1)
    if not ok then
        logs:write("error",
            string.format("[services/grid/lock/unlock.lua] Ошибка выполнения запроса. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "Ошибка выполнения запроса"
    end

    logs:write("info",
        string.format("[services/grid/lock/unlock.lua] Клетка разблокирована. X: %d, Y: %d",
            x, y))

    return true
end

return unlock