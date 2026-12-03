-- game/services/ai/settings/set_model.lua
local logs = require("luhtp.logs")
local ai_conversation_set_model = require("services.ai.conversation.set_model")
local ai_active_get = require("services.ai.active.get")

local set_model = function (user_id, conversation_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/settings/set_model.lua] ID пользователя должен быть целым числом. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.model_invalid"
    end

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/settings/set_model.lua] ID диалога должен быть целым числом. User_ID: %d, Conversation_ID: %s, Тип: %s",
                user_id, tostring(conversation_id), type(conversation_id)))
        return nil, "ai.model_invalid"
    end

    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/settings/set_model.lua] ID модели должен быть целым числом. User_ID: %d, Conversation_ID: %d, Model_ID: %s, Тип: %s",
                user_id, conversation_id, tostring(model_id), type(model_id)))
        return nil, "ai.model_invalid"
    end

    local active, active_err = ai_active_get(user_id)

    if active_err then
        logs:write("error",
            string.format("[services/ai/settings/set_model.lua] Ошибка проверки активного ИИ-запроса. User_ID: %d, Ошибка: %s",
                user_id, tostring(active_err)))
        return nil, active_err
    end

    if active then
        logs:write("warning",
            string.format("[services/ai/settings/set_model.lua] Нельзя менять модель во время генерации. User_ID: %d, Conversation_ID: %d",
                user_id, conversation_id))
        return nil, "ai.busy"
    end

    local ok, err = ai_conversation_set_model(user_id, conversation_id, model_id)

    if not ok then
        logs:write("error",
            string.format("[services/ai/settings/set_model.lua] Не удалось изменить модель диалога. User_ID: %d, Conversation_ID: %d, Model_ID: %d, Ошибка: %s",
                user_id, conversation_id, model_id, tostring(err)))
        return nil, err
    end

    logs:write("info",
        string.format("[services/ai/settings/set_model.lua] Модель диалога изменена. User_ID: %d, Conversation_ID: %d, Model_ID: %d",
            user_id, conversation_id, model_id))

    return true
end

return set_model