-- game/services/grid/cell/price.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")

local price = function (user_id, x, y)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/price.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/price.lua] Позиция x должна быть целым числом. X: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/price.lua] Позиция y должна быть целым числом. Y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local row, err = user_get_key(user_id, "creation_cost, count_cells", true)
    if not row then
        logs:write("error",
            string.format("[services/grid/cell/price.lua] Не удалось получить данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.player_not_found"
    end

    local current_price = row[1]
    local count_cells = row[2]
    if type(current_price) ~= "number" or current_price < 1 or type(count_cells) ~= "number" or count_cells < 0 then
        logs:write("error",
            string.format("[services/grid/cell/price.lua] Некорректные данные игрока. user_id: %d, creation_cost: %s, count_cells: %s",
                user_id, tostring(current_price), tostring(count_cells)))
        return nil, "common.execute_failed"
    end

    local stmt, prepare_err = sqlite:prepare([[
        SELECT COUNT(*) FROM cells
        WHERE user_id = ? AND (
            (x = ? AND y = ?) OR
            (x = ? AND y = ?) OR
            (x = ? AND y = ?) OR
            (x = ? AND y = ?)
        );
    ]])
    if not stmt then
        logs:write("error",
            string.format("[services/grid/cell/price.lua] Ошибка подготовки запроса соседних клеток. user_id: %d, X: %d, Y: %d, ошибка: %s",
                user_id, x, y, tostring(prepare_err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id, x - 1, y, x + 1, y, x, y - 1, x, y + 1)
    local res = stmt:step()
    if res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/grid/cell/price.lua] Ошибка получения соседних клеток. user_id: %d, X: %d, Y: %d, код: %s, ошибка: %s",
                user_id, x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local adjacent = stmt:get_value(0)
    local multiplier = 2 + 0.25 * count_cells / 100
    if adjacent > 1 then
        multiplier = multiplier - 0.2 * (adjacent - 1)
    end

    local new_price = current_price * multiplier
    logs:write("info",
        string.format("[services/grid/cell/price.lua] Цена клетки рассчитана. user_id: %d, X: %d, Y: %d, price: %s, new_price: %s, adjacent: %d",
            user_id, x, y, tostring(current_price), tostring(new_price), adjacent))

    return current_price, new_price, adjacent
end

return price