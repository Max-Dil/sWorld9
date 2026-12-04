-- game/rest/ws/handlers/messages/mail/edit.lua
local logs = require("luhtp.logs")
local mail_edit = require("services.mail.edit")

local edit = function (result, data, ws)
    local user_id = ws.user_id
    local message_id = data.message_id
    local body = data.body

    if type(message_id) ~= "number" or message_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/edit.lua] Некорректный id сообщения. user_id: %d, тип: %s",
                user_id, type(message_id)))
        result.error = "mail.message_invalid"
        return
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/edit.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        result.error = "mail.body_invalid"
        return
    end

    if #body > 1000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/edit.lua] Тело сообщения слишком длинное. user_id: %d, размер: %d",
                user_id, #body))
        result.error = "mail.body_invalid"
        return
    end

    local response, err = mail_edit(user_id, message_id, body, ws.host)

    if not response then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/edit.lua] Не удалось отредактировать сообщение. user_id: %d, message_id: %d, код: %s",
                user_id, message_id, tostring(err)))
        result.error = err or "mail.edit_failed"
        return
    end

    if type(response) == "table" then
        result.data = response
    elseif type(response) == "string" then
        result.data = response
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/edit.lua] Сообщение отредактировано. user_id: %d, message_id: %d",
            user_id, message_id))
end

return edit