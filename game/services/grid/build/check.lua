-- game/services/grid/build/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/check.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/check.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM cells
        WHERE x = ? AND y = ?
          AND build_type  IS NOT NULL AND build_type  > 0
          AND build_level IS NOT NULL AND build_level > 0;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/build/check.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    return res == sqlite.ROW
end

return check