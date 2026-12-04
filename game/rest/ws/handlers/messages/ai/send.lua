-- game/rest/ws/handlers/messages/ai/send.lua
local logs = require("luhtp.logs")
local ai_send = require("services.ai.send")

local send = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id
    local message = data.message

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/send.lua] Некорректный id диалога. user_id: %d, тип: %s",
                user_id, type(conversation_id)))
        result.error = "ai.conversation_invalid"
        return
    end

    if type(message) ~= "string" or message == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(message)))
        result.error = "ai.body_invalid"
        return
    end

    local response, err = ai_send(user_id, conversation_id, message, ws.host)

    if not response then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/send.lua] Не удалось отправить сообщение. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "ai.send_failed"
        return
    end

    result.data = response

    logs:write("info",
        string.format("[rest/ws/handlers/messages/ai/send.lua] Ответ ИИ получен. user_id: %d, conversation_id: %d",
            user_id, conversation_id))
end

return send