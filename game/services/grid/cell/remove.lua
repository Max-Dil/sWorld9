-- game/services/grid/cell/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local remove = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local stmt, err = sqlite:prepare([[
        DELETE FROM cells
        WHERE x = ? AND y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/cell/remove.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/cell/remove.lua] Ошибка удаления клетки. Ошибка: %s, X: %d, Y: %d",
                tostring(sqlite:errmsg()), x, y))
        return nil, "Ошибка удаления клетки"
    end

    if sqlite:changes() == 0 then
        logs:write("warning",
            string.format("[services/grid/cell/remove.lua] Пытались удалить несуществующую клетку. X: %d, Y: %d",
                x, y))
        return nil, "Клетка не найдена"
    end

    logs:write("info",
        string.format("[services/grid/cell/remove.lua] Удалена клетка. X: %d, Y: %d",
            x, y))

    return true
end

return remove