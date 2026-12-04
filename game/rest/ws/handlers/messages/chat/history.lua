-- game/rest/ws/handlers/messages/chat/history.lua
local logs = require("luhtp.logs")
local chat_history = require("services.chat.get_history")

local history = function (result, data, ws)
    local user_id = ws.user_id
    local limit = data.limit

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/history.lua] Некорректный лимит. user_id: %d, limit: %s",
                user_id, tostring(limit)))
        result.error = "chat.limit_invalid"
        return
    end

    local res, err = chat_history(limit)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/history.lua] Не удалось получить историю. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "chat.history_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/chat/history.lua] История чата получена. user_id: %d",
            user_id))
end

return history