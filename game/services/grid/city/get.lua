-- game/services/grid/city/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/get.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/get.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local stmt, err = sqlite:prepare([[
        SELECT cells.user_id, cities.city_name, cells.is_active
        FROM cities
        JOIN cells ON cells.x = cities.x AND cells.y = cities.y
        WHERE cities.x = ? AND cities.y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/city/get.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_names_values()
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/city/get.lua] Город не найден. X: %d, Y: %d",
                x, y))
        return nil, "Город не найден"
    else
        logs:write("error",
            string.format("[services/grid/city/get.lua] Ошибка выполнения запроса. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "Ошибка выполнения запроса"
    end
end

return get