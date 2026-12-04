-- game/rest/ws/handlers/messages/mail/read.lua
local logs = require("luhtp.logs")
local mail_read = require("services.mail.read")

local read = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/read.lua] Некорректный id диалога. user_id: %d, conversation_id: %s",
                user_id, tostring(conversation_id)))
        result.error = "mail.conversation_invalid"
        return
    end

    local res, err = mail_read(user_id, conversation_id)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/read.lua] Не удалось пометить прочитанным. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "mail.history_failed"
        return
    end

    result.data = conversation_id

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/read.lua] Диалог помечен прочитанным. user_id: %d, conversation_id: %d",
            user_id, conversation_id))
end

return read