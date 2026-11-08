-- game/services/grid/lock/get.lua
local logs = require("luhtp.logs")
local get_key = require("services.grid.get_key")

local get = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/lock/get.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/lock/get.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local is_active, err = get_key(x, y, "is_active")

    if is_active == nil then
        logs:write("error",
            string.format("[services/grid/lock/get.lua] Не удалось получить данные клетки. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, err or "Не удалось получить данные клетки"
    end

    if is_active == 1 then
        return true
    end

    return false
end

return get