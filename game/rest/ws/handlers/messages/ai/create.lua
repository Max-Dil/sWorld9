-- game/rest/ws/handlers/messages/ai/create.lua
local logs = require("luhtp.logs")
local ai_conversation_create = require("services.ai.conversation.create")
local states_limit = require("states.ai.limit")

local create = function (result, data, ws)
    local user_id = ws.user_id
    local model_id = data.model_id

    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/create.lua] Некорректный id модели. user_id: %d, тип: %s",
                user_id, type(model_id)))
        result.error = "ai.model_invalid"
        return
    end

    local conversation_id, err = ai_conversation_create(user_id, model_id)

    if not conversation_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/create.lua] Не удалось создать ИИ-чат. user_id: %d, model_id: %s, код: %s",
                user_id, tostring(model_id), tostring(err)))
        result.error = err or "ai.create_failed"
        return
    end

    result.data = {
        conversation_id = conversation_id,
        model_id = model_id,
        include_userdata = true,
        spent = 0,
        context_limit = states_limit.context
    }

    logs:write("info",
        string.format("[rest/ws/handlers/messages/ai/create.lua] ИИ-чат создан. user_id: %d, conversation_id: %s, model_id: %d",
            user_id, tostring(conversation_id), model_id))
end

return create