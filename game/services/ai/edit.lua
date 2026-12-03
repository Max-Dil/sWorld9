-- game/services/ai/edit.lua
local logs = require("luhtp.logs")
local transaction = require("services.transaction")
local ai_generate_run = require("services.ai.generate.run")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_check_model = require("services.ai.conversation.check_model")
local ai_active_get = require("services.ai.active.get")
local states_ai_limit = require("states.ai.limit")
local sqlite = require("db.sqlite.sqlite")
local ws_messages = require("rest.ws.modules.messages")

local edit = function (user_id, conversation_id, message_id, body, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0
        or type(message_id) ~= "number" or message_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Некорректные id. user_id: %s, conversation_id: %s, message_id: %s",
                tostring(user_id), tostring(conversation_id), tostring(message_id)))
        return nil, "ai.edit_failed"
    end

    if type(ip) ~= "string" or ip == "" then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Некорректный ip. user_id: %d, ip: %s",
                user_id, tostring(ip)))
        ip = nil
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        return nil, "ai.body_invalid"
    end

    if #body > states_ai_limit.max_message then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Сообщение слишком длинное. user_id: %d, размер: %d, лимит: %d",
                user_id, #body, states_ai_limit.max_message))
        return nil, "ai.body_invalid"
    end

    local ai_row, row_err = ai_conversation_get_row(user_id, conversation_id)

    if not ai_row then
        logs:write("error",
            string.format("[services/ai/edit.lua] Не удалось получить ИИ-чат. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(row_err)))
        return nil, row_err
    end

    local ok_model, model_err = ai_conversation_check_model(user_id, ai_row.model_id)

    if not ok_model then
        logs:write("error",
            string.format("[services/ai/edit.lua] Некорректная модель ИИ-чата. user_id: %d, conversation_id: %d, model_id: %s, ошибка: %s",
                user_id, conversation_id, tostring(ai_row.model_id), tostring(model_err)))
        return nil, model_err
    end

    local stmt, stmt_err = sqlite:prepare([[
        SELECT sender_id, kind
        FROM messages
        WHERE id = ? AND conversation_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/edit.lua] Не удалось подготовить запрос сообщения. conversation_id: %d, message_id: %d, ошибка: %s",
                conversation_id, message_id, tostring(stmt_err or sqlite:errmsg())))
        return nil, "ai.edit_failed"
    end

    stmt:bind_values(message_id, conversation_id)
    local step_res = stmt:step()

    if step_res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Сообщение не найдено. user_id: %d, conversation_id: %d, message_id: %d",
                user_id, conversation_id, message_id))
        return nil, "ai.message_invalid"
    end

    if step_res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/ai/edit.lua] Ошибка чтения сообщения. conversation_id: %d, message_id: %d, код: %s, ошибка: %s",
                conversation_id, message_id, tostring(step_res), tostring(sqlite:errmsg())))
        return nil, "ai.edit_failed"
    end

    local sender_id = stmt:get_value(0)
    local kind = stmt:get_value(1)

    if kind ~= "ai" or sender_id ~= user_id then
        logs:write("warning",
            string.format("[services/ai/edit.lua] Редактировать можно только свои сообщения ИИ-чата. user_id: %d, message_id: %d",
                user_id, message_id))
        return nil, "ai.message_invalid"
    end

    if ai_active_get(user_id) then
        logs:write("warning",
            string.format("[services/ai/edit.lua] У игрока уже выполняется ИИ-запрос. user_id: %d",
                user_id))
        return nil, "ai.busy"
    end

    local tx_error

    local ok, tx_err = transaction("services/ai/edit.lua", function ()
        local update_res, update_err = sqlite:execute(
            "UPDATE messages SET body = ? WHERE id = ? AND conversation_id = ?",
            body, message_id, conversation_id)

        if update_res ~= sqlite.DONE then
            tx_error = "ai.edit_failed"
            logs:write("error",
                string.format("[services/ai/edit.lua] Не удалось обновить сообщение. user_id: %d, message_id: %d, ошибка: %s",
                    user_id, message_id, tostring(update_err or sqlite:errmsg())))
            error(tx_error)
        end

        local delete_res, delete_err = sqlite:execute(
            "DELETE FROM messages WHERE conversation_id = ? AND id > ?",
            conversation_id, message_id)

        if delete_res ~= sqlite.DONE then
            tx_error = "ai.edit_failed"
            logs:write("error",
                string.format("[services/ai/edit.lua] Не удалось удалить последующие сообщения. user_id: %d, conversation_id: %d, message_id: %d, ошибка: %s",
                    user_id, conversation_id, message_id, tostring(delete_err or sqlite:errmsg())))
            error(tx_error)
        end
    end)

    if not ok then
        logs:write("error",
            string.format("[services/ai/edit.lua] Ошибка редактирования. user_id: %d, conversation_id: %d, message_id: %d, ошибка: %s",
                user_id, conversation_id, message_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "ai.edit_failed"
    end

    ws_messages.send(user_id, {
        type = "mail_edited",
        data = {
            conversation_id = conversation_id,
            message_id = message_id,
            body = body
        }
    })

    ws_messages.send(user_id, {
        type = "ai_truncated",
        data = {
            conversation_id = conversation_id,
            after_message_id = message_id
        }
    })

    local started, gen_err = ai_generate_run(user_id, conversation_id, ai_row.model_id, message_id, ip)

    if not started then
        logs:write("error",
            string.format("[services/ai/edit.lua] Не удалось запустить перегенерацию. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(gen_err)))
        return { error = gen_err }
    end

    logs:write("info",
        string.format("[services/ai/edit.lua] Сообщение отредактировано, запущена перегенерация. user_id: %d, conversation_id: %d, message_id: %d",
            user_id, conversation_id, message_id))

    return started.request_id
end

return edit