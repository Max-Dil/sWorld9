-- game/rest/ws/handlers/messages/mail/list.lua
local logs = require("luhtp.logs")
local mail_list = require("services.mail.list")

local list = function (result, data, ws)
    local user_id = ws.user_id

    local page = data.page
    local limit = data.limit

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/list.lua] Некорректная страница. user_id: %d, page: %s",
                user_id, tostring(page)))
        result.error = "mail.page_invalid"
        return
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/list.lua] Некорректный лимит. user_id: %d, limit: %s",
                user_id, tostring(limit)))
        result.error = "mail.limit_invalid"
        return
    end

    local res, err = mail_list(user_id, page, limit)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/mail/list.lua] Ошибка получения списка диалогов. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "mail.list_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/list.lua] Список диалогов получен. user_id: %d",
            user_id))
end

return list