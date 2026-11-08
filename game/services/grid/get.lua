-- game/services/grid/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/get.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/get.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            cells.user_id,
            cells.invader_id,
            cells.army_id,
            cells.wood,
            cells.stone,
            cells.iron,
            cells.gold,
            cells.build_type,
            cells.build_level,
            cells.army_type,
            cells.army_count,
            cells.defender,
            cells.is_active,
            cities.city_name
        FROM cells
        LEFT JOIN cities ON cities.x = cells.x AND cities.y = cells.y
        WHERE cells.x = ? AND cells.y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/get.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_names_values()
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/get.lua] Клетка не найдена. X: %d, Y: %d", x, y))
        return nil, "Клетка не найдена"
    else
        logs:write("error",
            string.format("[services/grid/get.lua] Ошибка выполнения запроса. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "Ошибка выполнения запроса"
    end
end

return get