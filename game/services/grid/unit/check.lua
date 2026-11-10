-- game/services/grid/unit/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/check.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/check.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM cells
        WHERE x = ? AND y = ?
            AND army_type  IS NOT NULL AND army_type  > 0
            AND army_count IS NOT NULL AND army_count > 0;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/unit/check.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()
    return res == sqlite.ROW
end

return check