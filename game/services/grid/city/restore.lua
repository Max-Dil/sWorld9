-- game/services/grid/city/restore.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local restore = function (x, y, city_name)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/restore.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/restore.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(city_name) ~= "string" or city_name == "" then
        logs:write("warning",
            string.format("[services/grid/city/restore.lua] Название города должно быть непустой строкой. NAME: %s, Тип: %s",
                tostring(city_name), type(city_name)))
        return nil, "city.name_invalid"
    end

    local stmt, err = sqlite:prepare([[
        INSERT OR IGNORE INTO cities (x, y, city_name)
        VALUES (?, ?, ?);
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/city/restore.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y, city_name)

    local res = stmt:step()

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/city/restore.lua] Ошибка восстановления города. Ошибка: %s, X: %d, Y: %d, NAME: %s",
                tostring(sqlite:errmsg()), x, y, city_name))
        return nil, "city.create_failed"
    end

    logs:write("info",
        string.format("[services/grid/city/restore.lua] Восстановлен город. X: %d, Y: %d, NAME: %s",
            x, y, city_name))

    return true
end

return restore