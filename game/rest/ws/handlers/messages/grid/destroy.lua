-- game/rest/ws/handlers/messages/grid/destroy.lua
local logs = require("luhtp.logs")
local grid_destroy = require("services.grid.destroy")
local messages = require("rest.ws.modules.messages")

local destroy = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/destroy.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/destroy.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local ok, err = grid_destroy(user_id, x, y)

    if not ok then
        local message = err or "grid.cell_remove_failed"
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/destroy.lua] Уничтожение клетки не выполнено. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, message))
        result.error = message
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/destroy.lua] Уничтожение клетки выполнено. user_id: %d, X: %d, Y: %d",
            user_id, x, y))

    messages.send_visible("cell_remove", { x = x, y = y })

    result.data = { x = x, y = y } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return destroy