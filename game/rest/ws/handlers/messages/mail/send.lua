-- game/rest/ws/handlers/messages/mail/send.lua
local logs = require("luhtp.logs")
local mail_send = require("services.mail.send")

local send = function (result, data, ws)
    local user_id = ws.user_id
    local recipient = data.recipient
    local body = data.body

    if recipient == nil or (type(recipient) ~= "number" and type(recipient) ~= "string") then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/send.lua] Некорректный получатель. user_id: %d, тип: %s",
                user_id, type(recipient)))
        result.error = "mail.recipient_invalid"
        return
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/send.lua] Некорректное тело сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        result.error = "mail.body_invalid"
        return
    end

    if #body > 1000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/send.lua] Тело сообщения слишком длинное. user_id: %d, размер: %d",
                user_id, #body))
        result.error = "mail.body_invalid"
        return
    end

    local conversation_id, peer_id, cost, message_id, created_at = mail_send(user_id, recipient, body)

    if not conversation_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/send.lua] Не удалось отправить сообщение. user_id: %d, код: %s",
                user_id, tostring(peer_id)))
        result.error = peer_id or "mail.send_failed"
        return
    end

    result.data = {
        conversation_id = conversation_id,
        peer_id = peer_id,
        message_id = message_id,
        created_at = created_at
    }

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/send.lua] Сообщение отправлено. user_id: %d, conversation_id: %s, peer_id: %s",
            user_id, tostring(conversation_id), tostring(peer_id)))
end

return send