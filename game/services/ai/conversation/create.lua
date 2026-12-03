-- game/services/ai/conversation/create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local ai_conversation_check_model = require("services.ai.conversation.check_model")

local create = function (user_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/create.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/create.lua] Некорректный id модели. user_id: %d, model_id: %s",
                user_id, tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    local ok_model, model_err = ai_conversation_check_model(user_id, model_id)

    if not ok_model then
        return nil, model_err
    end

    local tx_error
    local conversation_id
    local now = os.time()

    local ok, err = transaction("services/ai/conversation/create.lua", function ()
        local res, exec_err = sqlite:execute(
            "INSERT INTO conversations (kind, created_at) VALUES ('ai', ?)",
            now)

        if res ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error",
                string.format("[services/ai/conversation/create.lua] Не удалось создать диалог. user_id: %d, код: %s, ошибка: %s",
                    user_id, tostring(res), tostring(exec_err or sqlite:errmsg())))
            error(tx_error)
        end

        conversation_id = sqlite.db:last_insert_rowid()

        local mres, merr = sqlite:execute(
            "INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?)",
            conversation_id, user_id)

        if mres ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error",
                string.format("[services/ai/conversation/create.lua] Не удалось добавить участника. conversation_id: %d, user_id: %d, ошибка: %s",
                    conversation_id, user_id, tostring(merr or sqlite:errmsg())))
            error(tx_error)
        end

        local ares, aerr = sqlite:execute([[
            INSERT INTO ai_conversations (conversation_id, user_id, model_id, include_userdata, spent, created_at)
            VALUES (?, ?, ?, 1, 0, ?)
        ]], conversation_id, user_id, model_id, now)

        if ares ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error",
                string.format("[services/ai/conversation/create.lua] Не удалось создать ИИ-диалог. conversation_id: %d, ошибка: %s",
                    conversation_id, tostring(aerr or sqlite:errmsg())))
            error(tx_error)
        end
    end)

    if not ok then
        logs:write("error",
            string.format("[services/ai/conversation/create.lua] Ошибка создания ИИ-диалога. user_id: %d, model_id: %d, ошибка: %s",
                user_id, model_id, tostring(tx_error or err)))
        return nil, tx_error or "ai.create_failed"
    end

    logs:write("info",
        string.format("[services/ai/conversation/create.lua] Создан ИИ-диалог. user_id: %d, conversation_id: %d, model_id: %d",
            user_id, conversation_id, model_id))

    return conversation_id
end

return create