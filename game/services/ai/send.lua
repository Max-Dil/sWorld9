-- game/services/ai/send.lua
local logs = require("luhtp.logs")
local transaction = require("services.transaction")
local ai_generate_check_daily_limit = require("services.ai.generate.check_daily_limit")
local ai_generate_run = require("services.ai.generate.run")
local ai_generate_constants = require("services.ai.generate.constants")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_check_model = require("services.ai.conversation.check_model")
local userdata_mod = require("services.ai.userdata")
local ai_active_get = require("services.ai.active.get")
local states_limit = require("states.ai.limit")
local user_get_key = require("services.user.get_key")
local mail_insert = require("services.mail.insert")

local send = function (user_id, conversation_id, body, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/send.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(ip) ~= "string" or ip == "" then
        logs:write("warning", string.format(
            "[services/ai/send.lua] Некорректный ip. user_id: %d, ip: %s",
                user_id, tostring(ip)))
        ip = nil
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[services/ai/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        return nil, "ai.body_invalid"
    end

    if #body > states_limit.max_message then
        logs:write("warning", string.format(
            "[services/ai/send.lua] Сообщение слишком длинное. user_id: %d, размер: %d, лимит: %d",
                user_id, #body, states_limit.max_message))
        return nil, "ai.body_invalid"
    end

    local ai_row, row_err = ai_conversation_get_row(user_id, conversation_id)

    if not ai_row then
        return nil, row_err
    end

    local ok_model, model_err = ai_conversation_check_model(user_id, ai_row.model_id)

    if not ok_model then
        return nil, model_err
    end

    local blocked, blocked_data = ai_generate_check_daily_limit(user_id, conversation_id, ai_row.model_id, ip)

    if blocked == nil then
        logs:write("error", string.format(
            "[services/ai/send.lua] Ошибка проверки дневного лимита. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(blocked_data)))
        return nil, blocked_data
    end

    if blocked then
        if type(blocked) ~= "table" then
            return nil, "ai.limit_failed"
        end

        return true
    end

    if ai_active_get(user_id) then
        logs:write("warning", string.format(
            "[services/ai/send.lua] У игрока уже выполняется ИИ-запрос. user_id: %d", user_id))
        return nil, "ai.busy"
    end

    local username = user_get_key(user_id, "username")

    if type(username) ~= "string" then
        logs:write("warning", string.format(
            "[services/ai/send.lua] Не удалось получить имя игрока. user_id: %d", user_id))
        username = nil
    end

    local snapshot, snap_err = userdata_mod(user_id)

    if not snapshot then
        return nil, snap_err
    end

    local tx_error
    local message_id
    local created_at

    local tx_callback = function ()
        local msg_id, ins_err = mail_insert.insert_message(
            conversation_id, user_id, username, "ai", nil, body, snapshot, ai_generate_constants.ai_expires_at)

        if not msg_id then
            tx_error = "ai.send_failed"
            logs:write("error", string.format(
                "[services/ai/send.lua] Не удалось вставить сообщение. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conversation_id, tostring(ins_err)))
            error(tx_error)
        end

        message_id = msg_id
        created_at = os.time()
    end

    local ok, err = transaction("services/ai/send.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/ai/send.lua] Ошибка отправки сообщения. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(tx_error or err)))
        return nil, tx_error or "ai.send_failed"
    end

    local started, gen_err = ai_generate_run(user_id, conversation_id, ai_row.model_id, nil, ip)

    if not started then
        logs:write("error", string.format(
            "[services/ai/send.lua] Не удалось запустить генерацию. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(gen_err)))
        return {
            message_id = message_id,
            created_at = created_at,
            error = gen_err
        }
    end

    logs:write("info", string.format(
        "[services/ai/send.lua] Сообщение отправлено в ИИ-чат. user_id: %d, conversation_id: %d, message_id: %d",
            user_id, conversation_id, message_id))

    return {
        request_id = started.request_id,
        context_bytes = started.context_bytes,
        message_id = message_id,
        created_at = created_at
    }
end

return send