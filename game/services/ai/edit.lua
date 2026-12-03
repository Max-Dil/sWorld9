-- game/services/ai/edit.lua
local logs = require("luhtp.logs")
local transaction = require("services.transaction")
local ai_generate_run = require("services.ai.generate.run")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_check_model = require("services.ai.conversation.check_model")
local ai_active_get = require("services.ai.active.get")
local states_limit = require("states.ai.limit")
local sqlite = require("db.sqlite.sqlite")
local push_messages = require("rest.ws.modules.messages")

local load_message = function (conversation_id, message_id)
    local stmt, err = sqlite:prepare([[
        SELECT id, sender_id, kind
        FROM messages
        WHERE id = ? AND conversation_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/edit.lua] Не удалось подготовить запрос сообщения. conversation_id: %d, message_id: %d, ошибка: %s",
                conversation_id, message_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.edit_failed"
    end

    stmt:bind_values(message_id, conversation_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            id = stmt:get_value(0),
            sender_id = stmt:get_value(1),
            kind = stmt:get_value(2)
        }
    elseif res == sqlite.DONE then
        return nil, "ai.message_invalid"
    else
        logs:write("error", string.format(
            "[services/ai/edit.lua] Ошибка чтения сообщения. conversation_id: %d, message_id: %d, код: %s, ошибка: %s",
                conversation_id, message_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "ai.edit_failed"
    end
end

local edit = function (user_id, conversation_id, message_id, body, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0
        or type(message_id) ~= "number" or message_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] Некорректные id. user_id: %s, conversation_id: %s, message_id: %s",
                tostring(user_id), tostring(conversation_id), tostring(message_id)))
        return nil, "ai.edit_failed"
    end

    if type(ip) ~= "string" or ip == "" then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] Некорректный ip. user_id: %d, ip: %s",
                user_id, tostring(ip)))
        ip = nil
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        return nil, "ai.body_invalid"
    end

    if #body > states_limit.max_message then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] Сообщение слишком длинное. user_id: %d, размер: %d, лимит: %d",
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

    local message, msg_err = load_message(conversation_id, message_id)

    if not message then
        return nil, msg_err
    end

    if message.kind ~= "ai" or message.sender_id ~= user_id then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] Редактировать можно только свои сообщения ИИ-чата. user_id: %d, message_id: %d",
                user_id, message_id))
        return nil, "ai.message_invalid"
    end

    if ai_active_get(user_id) then
        logs:write("warning", string.format(
            "[services/ai/edit.lua] У игрока уже выполняется ИИ-запрос. user_id: %d", user_id))
        return nil, "ai.busy"
    end

    local tx_error

    local tx_callback = function ()
        local res, err = sqlite:execute(
            "UPDATE messages SET body = ? WHERE id = ? AND conversation_id = ?",
            body, message_id, conversation_id)

        if res ~= sqlite.DONE then
            tx_error = "ai.edit_failed"
            logs:write("error", string.format(
                "[services/ai/edit.lua] Не удалось обновить сообщение. user_id: %d, message_id: %d, ошибка: %s",
                    user_id, message_id, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        local dres, derr = sqlite:execute(
            "DELETE FROM messages WHERE conversation_id = ? AND id > ?",
            conversation_id, message_id)

        if dres ~= sqlite.DONE then
            tx_error = "ai.edit_failed"
            logs:write("error", string.format(
                "[services/ai/edit.lua] Не удалось удалить последующие сообщения. user_id: %d, conversation_id: %d, message_id: %d, ошибка: %s",
                    user_id, conversation_id, message_id, tostring(derr or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/ai/edit.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/ai/edit.lua] Ошибка редактирования. user_id: %d, conversation_id: %d, message_id: %d, ошибка: %s",
                user_id, conversation_id, message_id, tostring(tx_error or err)))
        return nil, tx_error or "ai.edit_failed"
    end

    push_messages.send(user_id, {
        type = "mail_edited",
        data = {
            conversation_id = conversation_id,
            message_id = message_id,
            body = body
        }
    })

    push_messages.send(user_id, {
        type = "ai_truncated",
        data = {
            conversation_id = conversation_id,
            after_message_id = message_id
        }
    })

    local started, gen_err = ai_generate_run(user_id, conversation_id, ai_row.model_id, message_id, ip)

    if not started then
        logs:write("error", string.format(
            "[services/ai/edit.lua] Не удалось запустить перегенерацию. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(gen_err)))
        return { error = gen_err }
    end

    logs:write("info", string.format(
        "[services/ai/edit.lua] Сообщение отредактировано, запущена перегенерация. user_id: %d, conversation_id: %d, message_id: %d",
            user_id, conversation_id, message_id))

    return started.request_id
end

return edit