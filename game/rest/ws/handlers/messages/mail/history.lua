-- game/rest/ws/handlers/messages/mail/history.lua
local logs = require("luhtp.logs")
local mail_history = require("services.mail.history")

local history = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/history.lua] Некорректный id диалога. user_id: %d, conversation_id: %s",
                user_id, tostring(conversation_id)))
        result.error = "mail.conversation_invalid"
        return
    end

    local page = data.page
    local limit = data.limit

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/history.lua] Некорректная страница. user_id: %d, page: %s",
                user_id, tostring(page)))
        result.error = "mail.page_invalid"
        return
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/history.lua] Некорректный лимит. user_id: %d, limit: %s",
                user_id, tostring(limit)))
        result.error = "mail.limit_invalid"
        return
    end

    local res, err = mail_history(user_id, conversation_id, page, limit)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/history.lua] Не удалось получить историю. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "mail.history_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/history.lua] История диалога получена. user_id: %d, conversation_id: %d",
            user_id, conversation_id))
end

return history