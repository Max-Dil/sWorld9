-- game/rest/ws/handlers/messages/grid/cell/price.lua
local logs = require("luhtp.logs")
local cell_price = require("services.grid.cell.price")
local round = require("libs.round")

local price = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/price.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/price.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local current_price, new_price, adjacent = cell_price(user_id, x, y)

    if not current_price then
        local err = new_price or "common.execute_failed"
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/price.lua] Не удалось рассчитать цену клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                user_id, x, y, tostring(err)))
        result.error = err
        return
    end

    current_price = round(current_price, 2)
    new_price = round(new_price, 2)

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/cell/price.lua] Цена клетки рассчитана. user_id: %d, X: %d, Y: %d, price: %s, adjacent: %d",
            user_id, x, y, tostring(new_price), adjacent))

    result.data = {
        price = new_price,
        current_price = current_price,
        adjacent = adjacent
    }
end

return price