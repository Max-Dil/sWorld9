-- game/rest/ws/handlers/messages/grid/cell/revolt.lua
local logs = require("luhtp.logs")
local cell_revolt = require("services.grid.cell.revolt")
local mail_revolt_notify = require("services.mail.revolt_notify")
local telegram_notify_revolt = require("services.telegram.notify.revolt")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local revolt = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/revolt.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/revolt.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local ok, invader_id = cell_revolt(user_id, x, y)

    if not ok then
        result.error = invader_id or "grid.revolt_failed"
        return
    end

    local cell = grid_get(x, y)

    if cell then
        messages.send_visible("cell_update", cell, x, y)
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/cell/revolt.lua] Восстание выполнено. user_id: %d, invader_id: %s, X: %d, Y: %d",
            user_id, tostring(invader_id), x, y))

    local revolter_name = type(ws.username) == "string" and ws.username or tostring(user_id)
    local ok_notify, notify_err = mail_revolt_notify(user_id, invader_id, revolter_name, x, y)

    if not ok_notify then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/revolt.lua] Не удалось отправить уведомление о восстании. user_id: %d, invader_id: %d, ошибка: %s",
                user_id, invader_id, tostring(notify_err)))
    end

    local telegram_ok, telegram_err = telegram_notify_revolt(invader_id, revolter_name, x, y)

    if telegram_ok == nil then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/cell/revolt.lua] Не удалось отправить telegram-уведомление о восстании. user_id: %d, invader_id: %d, ошибка: %s",
                user_id, invader_id, tostring(telegram_err)))
    end
end

return revolt