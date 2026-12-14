-- game/rest/ws/handlers/messages/user/color_set.lua
local logs = require("luhtp.logs")
local user_color_set = require("services.user.color.set")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")

local color_set = function (result, _, ws)
    local user_id = ws.user_id

    local tx_error
    local changed_color
    local tx_callback = function ()
        local value, value_err = user_color_set(user_id)

        if not value then
            tx_error = value_err or "user.color_change_failed"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/user/color_set.lua] Смена цвета не выполнена. user_id: %d, ошибка: %s",
                    user_id, tostring(value_err)))
            error(tx_error)
        end

        changed_color = value
    end

    local ok, err = transaction("rest/ws/handlers/messages/user/color_set.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/user/color_set.lua] Смена цвета не выполнена. user_id: %s, ошибка: %s",
                tostring(user_id), tostring(message)))
        result.error = message
        return
    end

    result.data = { color = changed_color }

    messages.send_all({
        type = "user_color",
        data = { user_id = user_id, color = changed_color }
    })

    logs:write("info",
        string.format("[rest/ws/handlers/messages/user/color_set.lua] Цвет игрока изменён. user_id: %d, цвет: %s",
            user_id, changed_color))
end

return color_set