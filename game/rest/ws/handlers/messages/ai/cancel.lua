-- game/rest/ws/handlers/messages/ai/cancel.lua
local logs = require("luhtp.logs")
local ai_cancel = require("services.ai.cancel")

local cancel = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/cancel.lua] Некорректный id диалога. user_id: %d, тип: %s",
                user_id, type(conversation_id)))
        result.error = "ai.cancel_failed"
        return
    end

    local ok, err = ai_cancel(user_id, conversation_id)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/cancel.lua] Не удалось остановить генерацию. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "ai.cancel_failed"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/ai/cancel.lua] Генерация остановлена. user_id: %d, conversation_id: %d",
            user_id, conversation_id))
end

return cancel