-- game/rest/ws/handlers/messages/grid/cell/buy.lua
local logs = require("luhtp.logs")
local cell_buy = require("services.grid.cell.buy")
local cell_create = require("services.grid.cell.create")
local transaction = require("services.transaction")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local buy = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local invader_id
    local tx_error
    local tx_callback = function()
        local ok_buy, buy_result = cell_buy(user_id, x, y)
        if not ok_buy then
            tx_error = buy_result or "grid.cell_buy_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Покупка клетки не выполнена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(buy_result)))
            error(tx_error)
        end
        invader_id = buy_result

        local ok_create, create_err = cell_create(x, y, user_id, nil, nil, nil, nil, invader_id)
        if not ok_create then
            tx_error = create_err or "grid.cell_create_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Ошибка создания клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(create_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("rest/ws/handlers/messages/grid/cell/buy.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Покупка клетки не выполнена. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, message))
        result.error = message
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/cell/buy.lua] Покупка клетки выполнена. user_id: %d, X: %d, Y: %d",
            user_id, x, y))

    messages.send_visible("cell_update", grid_get(x, y), x, y) -- TODO: сделать local cell + if

    result.data = { x = x, y = y } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return buy