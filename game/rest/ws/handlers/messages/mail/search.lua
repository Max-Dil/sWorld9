-- game/rest/ws/handlers/messages/mail/search.lua
local logs = require("luhtp.logs")
local mail_search = require("services.mail.search")

local search = function (result, data, ws)
    local user_id = ws.user_id
    local name = data.name

    if type(name) ~= "string" or name:match("^%s*(.-)%s*$") == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/search.lua] Некорректное имя для поиска. user_id: %d, тип: %s",
                user_id, type(name)))
        result.error = "mail.recipient_invalid"
        return
    end

    local res, err = mail_search(user_id, name)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/search.lua] Поиск не выполнен. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "mail.search_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/search.lua] Поиск игроков выполнен. user_id: %d",
            user_id))
end

return search