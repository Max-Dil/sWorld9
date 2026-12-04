-- game/rest/ws/handlers/messages/chat/send.lua
local logs = require("luhtp.logs")
local chat_send = require("services.chat.send")

local send = function (result, data, ws)
    local user_id = ws.user_id
    local message = data.message

    if type(user_id) ~= "number" then
        logs:write("warning", "[rest/ws/handlers/messages/chat/send.lua] Отсутствует user_id в сессии")
        result.error = "chat.message_invalid"
        return
    end

    if type(message) ~= "string" or message == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(message)))
        result.error = "chat.message_invalid"
        return
    end

    if #message > 200 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Сообщение слишком длинное. user_id: %d, размер: %d",
                user_id, #message))
        result.error = "chat.message_invalid"
        return
    end

    local res, err = chat_send(user_id, message)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Не удалось отправить сообщение. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "chat.send_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/chat/send.lua] Сообщение отправлено в общий чат. user_id: %d",
            user_id))
end

return send