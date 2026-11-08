-- game/services/grid/city/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/check.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/check.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM cities
        WHERE x = ? AND y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/city/check.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    return stmt:step() == sqlite.ROW
end

return check