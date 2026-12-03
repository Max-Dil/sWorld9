-- game/services/ai/cancel.lua
local logs = require("luhtp.logs")
local ai_active_get = require("services.ai.active.get")

local cancel = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/cancel.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.cancel_failed"
    end

    local req = ai_active_get(user_id)

    if not req or req.conversation_id ~= conversation_id then
        logs:write("warning", string.format(
            "[services/ai/cancel.lua] Активный запрос не найден. user_id: %d, conversation_id: %d",
                user_id, conversation_id))
        return nil, "ai.not_active"
    end

    req.cancelled = true

    logs:write("info", string.format(
        "[services/ai/cancel.lua] Запрошена остановка генерации. user_id: %d, conversation_id: %d, req_id: %s",
            user_id, conversation_id, tostring(req.id)))

    return true
end

return cancel