-- game/rest/ws/handlers/messages/grid/unit/split.lua
local logs = require("luhtp.logs")
local unit_split = require("services.grid.unit.split")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local split = function (result, data, ws)
    local user_id = ws.user_id
    local x, y, amount = data.x, data.y, data.amount

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/split.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/split.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end
    if type(amount) ~= "number" or amount % 1 ~= 0 or amount <= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/split.lua] Некорректное количество. user_id: %s, amount: %s, тип: %s",
                tostring(user_id), tostring(amount), type(amount)))
        result.error = "unit.count_invalid"
        return
    end

    local ok, a, b = unit_split(x, y, amount, user_id)

    if not ok then
        local message = a or "unit.split_failed"
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/split.lua] Разделение не выполнено. user_id: %d, X: %d, Y: %d, amount: %d, ошибка: %s",
                user_id, x, y, amount, tostring(message)))
        result.error = message
        return
    end

    local tx, ty = a, b

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/unit/split.lua] Разделение выполнено. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, amount: %d",
            user_id, x, y, tx, ty, amount))

    local source_cell = grid_get(x, y)

    if source_cell then
        messages.send_visible("cell_update", source_cell, x, y)
    end

    local target_cell = grid_get(tx, ty)

    if target_cell then
        messages.send_visible("cell_update", target_cell, tx, ty)
    end

    result.data = { x = tx, y = ty } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return split