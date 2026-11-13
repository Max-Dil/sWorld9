-- game/services/grid/unit/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/get.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/get.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT invader_id, army_id, army_type, army_count, unit_timer
        FROM cells
        WHERE x = ? AND y = ?
            AND army_type  IS NOT NULL AND army_type  > 0
            AND army_count IS NOT NULL AND army_count > 0;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/unit/get.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_named_values()
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/unit/get.lua] Юнит не найден. X: %d, Y: %d",
                x, y))
        return nil, "unit.not_found"
    else
        logs:write("error",
            string.format("[services/grid/unit/get.lua] Ошибка выполнения запроса. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return get