-- game/services/grid/capital/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_type_id = require("states.build.type_id")

local ZONE_RADIUS = 5

local check = function (user_id, x, y)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/capital/check.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/capital/check.lua] Позиция x должна быть целым числом. X: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/capital/check.lua] Позиция y должна быть целым числом. Y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM cells
        WHERE build_type = ?
            AND user_id IS NOT NULL
            AND user_id != ?
            AND x >= ? AND x <= ?
            AND y >= ? AND y <= ?
            AND (x - ?) * (x - ?) + (y - ?) * (y - ?) <= ?
        LIMIT 1;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/capital/check.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(
        build_type_id.capital,
        user_id,
        x - ZONE_RADIUS, x + ZONE_RADIUS,
        y - ZONE_RADIUS, y + ZONE_RADIUS,
        x, x, y, y,
        ZONE_RADIUS * ZONE_RADIUS
    )

    local res = stmt:step()

    if res ~= sqlite.ROW and res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/capital/check.lua] Ошибка выполнения запроса. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return res == sqlite.ROW
end

return check