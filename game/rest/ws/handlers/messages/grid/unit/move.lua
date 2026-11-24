-- game/rest/ws/handlers/messages/grid/unit/move.lua
local logs = require("luhtp.logs")
local unit_move = require("services.grid.unit.move")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local move = function (result, data, ws)
    local user_id = ws.user_id
    local x, y, tx, ty = data.x, data.y, data.tx, data.ty

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end
    if type(tx) ~= "number" or tx % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Некорректная позиция tx. user_id: %s, TX: %s, тип: %s",
                tostring(user_id), tostring(tx), type(tx)))
        result.error = "common.x_invalid"
        return
    end
    if type(ty) ~= "number" or ty % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Некорректная позиция ty. user_id: %s, TY: %s, тип: %s",
                tostring(user_id), tostring(ty), type(ty)))
        result.error = "common.y_invalid"
        return
    end

    local ok, err = unit_move(x, y, tx, ty, user_id)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Перемещение не выполнено. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, ошибка: %s",
                user_id, x, y, tx, ty, tostring(err)))
        result.error = err or "unit.move_failed"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/unit/move.lua] Перемещение выполнено. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d",
            user_id, x, y, tx, ty))

    messages.send_visible("cell_update", grid_get(x, y), x, y) -- TODO: сделать local cell + if
    messages.send_visible("cell_update", grid_get(tx, ty), tx, ty) -- TODO: сделать local cell + if

    result.data = { x = tx, y = ty } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return move