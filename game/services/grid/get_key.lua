-- game/services/grid/get_key.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get_key = function (x, y, key, is_arr)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/get_key.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/get_key.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(key) ~= "string" or key == "" then
        logs:write("warning", string.format(
            "[services/grid/get_key.lua] key не является строкой или пустой. key: %s, тип: %s",
                tostring(key), type(key)))
        return nil, "grid.key_invalid"
    end

    local sql = "SELECT " .. key .. " FROM cells WHERE x = ? AND y = ?"
    local stmt, err = sqlite:prepare(sql)
    if not stmt then
        logs:write("error", string.format(
            "[services/grid/get_key.lua] Не удалось подготовить запрос. x: %d, y: %d, key: %s, sql: %s, ошибка: %s",
                x, y, key, sql, err or sqlite:errmsg()))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)
    local res = stmt:step()

    if res == sqlite.ROW then
        if is_arr then
            return stmt:get_values()
        else
            return stmt:get_value(0)
        end
    elseif res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/grid/get_key.lua] Данные клетки не найдены. x: %d, y: %d, key: %s",
                x, y, key))
        return nil, "grid.cell_data_not_found"
    else
        logs:write("error", string.format(
            "[services/grid/get_key.lua] Ошибка при выполнении запроса. x: %d, y: %d, key: %s, код: %s, ошибка: %s",
                x, y, key, tostring(res), sqlite:errmsg()))
        return nil, "common.execute_failed"
    end
end

return get_key