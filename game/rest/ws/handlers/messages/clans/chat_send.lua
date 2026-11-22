-- game/rest/ws/handlers/messages/clans/chat_send.lua
local logs = require("luhtp.logs")
local clans_chat_send = require("services.clans.chat_send")

local chat_send = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/chat_send.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_chat_send(user_id, data.message)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/chat_send.lua] Сообщение не отправлено. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.chat_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/chat_send.lua] Сообщение в чат клана отправлено. user_id: %d, conversation_id: %d",
            user_id, res.conversation_id))
end

return chat_send