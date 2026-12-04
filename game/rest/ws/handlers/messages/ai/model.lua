-- game/rest/ws/handlers/messages/ai/model.lua
local logs = require("luhtp.logs")
local ai_settings_set_model = require("services.ai.settings.set_model")
local states_models = require("states.ai.models")

local model = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id
    local model_id = data.model_id

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/model.lua] Некорректный id диалога. user_id: %d, тип: %s",
                user_id, type(conversation_id)))
        result.error = "ai.conversation_invalid"
        return
    end

    if type(model_id) ~= "number" or model_id % 1 ~= 0 or states_models[model_id] == nil then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/model.lua] Некорректный id модели. user_id: %d, model_id: %s",
                user_id, tostring(model_id)))
        result.error = "ai.model_invalid"
        return
    end

    local ok, err = ai_settings_set_model(user_id, conversation_id, model_id)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/model.lua] Не удалось сменить модель. user_id: %d, conversation_id: %d, model_id: %d, код: %s",
                user_id, conversation_id, model_id, tostring(err)))
        result.error = err or "ai.model_failed"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/ai/model.lua] Модель ИИ-чата изменена. user_id: %d, conversation_id: %d, model_id: %d",
            user_id, conversation_id, model_id))
end

return model