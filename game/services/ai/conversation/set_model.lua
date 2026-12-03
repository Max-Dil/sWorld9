-- game/services/ai/conversation/set_model.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_check_model = require("services.ai.conversation.check_model")

local set_model = function (user_id, conversation_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/set_model.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/set_model.lua] Некорректный id модели. user_id: %d, conversation_id: %d, model_id: %s",
                user_id, conversation_id, tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    local row, err = ai_conversation_get_row(user_id, conversation_id)

    if not row then
        return nil, err
    end

    local ok_model, model_err = ai_conversation_check_model(user_id, model_id)

    if not ok_model then
        return nil, model_err
    end

    local res, uerr = sqlite:execute(
        "UPDATE ai_conversations SET model_id = ? WHERE conversation_id = ? AND user_id = ?",
        model_id, conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/ai/conversation/set_model.lua] Не удалось сменить модель. conversation_id: %d, model_id: %d, ошибка: %s",
                conversation_id, model_id, tostring(uerr or sqlite:errmsg())))
        return nil, "ai.model_failed"
    end

    logs:write("info",
        string.format("[services/ai/conversation/set_model.lua] Модель ИИ-диалога изменена. user_id: %d, conversation_id: %d, model_id: %d",
            user_id, conversation_id, model_id))

    return true
end

return set_model