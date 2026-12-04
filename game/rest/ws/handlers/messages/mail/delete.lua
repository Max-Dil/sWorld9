-- game/rest/ws/handlers/messages/mail/delete.lua
local logs = require("luhtp.logs")
local mail_delete = require("services.mail.delete")

local delete = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/delete.lua] Некорректный id диалога. user_id: %d, тип: %s",
                user_id, type(conversation_id)))
        result.error = "mail.conversation_invalid"
        return
    end

    local ok, err = mail_delete(user_id, conversation_id)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/delete.lua] Не удалось удалить чат. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "mail.delete_failed"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/delete.lua] Диалог удалён. user_id: %d, conversation_id: %d",
            user_id, conversation_id))
end

return delete