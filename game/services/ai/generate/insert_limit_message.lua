-- game/services/ai/generate/insert_limit_message.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local transaction = require("services.transaction")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local states_ai_models = require("states.ai.models")
local ai_generate_constants = require("services.ai.generate.constants")

local insert_limit_message = function (user_id, conversation_id, model_id, limit_type)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/insert_limit_message.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/insert_limit_message.lua] Некорректный идентификатор диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/insert_limit_message.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        return nil, "ai.model_invalid"
    end
    if limit_type ~= nil and limit_type ~= "user" and limit_type ~= "ip" then
        logs:write("warning",
            string.format("[services/ai/generate/insert_limit_message.lua] Некорректный тип лимита. Limit_Type: %s, Тип: %s",
                tostring(limit_type), type(limit_type)))
        return nil, "ai.limit_type_invalid"
    end

    local model_name = states_ai_models[model_id] or "AI"
    local is_ip = limit_type == "ip"
    local body = is_ip and ai_generate_constants.limit_body_ip or ai_generate_constants.limit_body

    local data = { limit = true, model_id = model_id }
    if is_ip then
        data.limit_type = "ip"
    end

    local data_json
    local ok_data, encoded_data = pcall(cjson.encode, data)
    if ok_data then
        data_json = encoded_data
    else
        logs:write("warning",
            string.format("[services/ai/generate/insert_limit_message.lua] Не удалось сериализовать данные лимита. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(encoded_data)))
    end

    local tx_error
    local tx_detail
    local message_id
    local created_at

    local tx_callback = function ()
        local msg_id, ins_err = mail_insert_insert_message(
            conversation_id, nil, model_name, "ai", nil, body, data_json, ai_generate_constants.ai_expires_at)

        if not msg_id then
            tx_error = "ai.limit_failed"
            tx_detail = ins_err
            error(tx_error)
        end

        if not mail_insert_mark_unread(conversation_id, user_id) then
            tx_error = "ai.limit_failed"
            error(tx_error)
        end

        message_id = msg_id
        created_at = os.time()
    end

    local ok, err = transaction("services/ai/generate/insert_limit_message.lua", tx_callback)

    if not ok then
        logs:write("error",
            string.format("[services/ai/generate/insert_limit_message.lua] Не удалось вставить сообщение об исчерпании лимита. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(tx_detail or tx_error or err)))
        return nil, tx_error or "ai.limit_failed"
    end

    mail_insert_push_mail_new(user_id, {
        conversation_id = conversation_id,
        kind = "ai",
        peer_name = nil,
        id = message_id,
        sender_id = nil,
        from_name = model_name,
        message_kind = "ai",
        subject = nil,
        body = body,
        data = data_json,
        created_at = created_at
    })

    logs:write("info",
        string.format("[services/ai/generate/insert_limit_message.lua] Дневной лимит ИИ исчерпан. User_ID: %d, Conversation_ID: %d, Тип: %s",
            user_id, conversation_id, is_ip and "ip" or "user"))

    return {
        message_id = message_id,
        created_at = created_at
    }
end

return insert_limit_message