-- game/services/ai/generate/finalize.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local transaction = require("services.transaction")
local ai_prompt = require("services.ai.prompt")
local ai_userdata_snapshot = require("services.ai.userdata.snapshot")
local ai_economy_cost_input = require("services.ai.economy.cost_input")
local ai_economy_cost_output = require("services.ai.economy.cost_output")
local ai_usage_add = require("services.ai.usage.add")
local ai_usage_get = require("services.ai.usage.get")
local ai_usage_limit_for = require("services.ai.usage.limit_for")
local ai_active_finish = require("services.ai.active.finish")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_add_spent = require("services.ai.conversation.add_spent")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local user_is_premium = require("services.user.is_premium")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local ws_messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local states_ai_models = require("states.ai.models")
local ai_generate_constants = require("services.ai.generate.constants")

local finalize = function (user_id, conversation_id, model_id, req, body_text, acc_len, status, loop_error, http_status, context_bytes, after_message_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный идентификатор диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        ai_active_finish(user_id)
        return nil, "ai.conversation_invalid"
    end
    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        ai_active_finish(user_id)
        return nil, "ai.model_invalid"
    end
    if type(req) ~= "table" then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный объект запроса. User_ID: %d, Тип: %s",
                user_id, type(req)))
        ai_active_finish(user_id)
        return nil, "ai.request_failed"
    end
    if type(body_text) ~= "string" then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный текст ответа. User_ID: %d, Тип: %s",
                user_id, type(body_text)))
        ai_active_finish(user_id)
        return nil, "ai.response_failed"
    end
    if type(acc_len) ~= "number" or acc_len ~= acc_len or acc_len < 0 or acc_len % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный размер ответа. User_ID: %d, Acc_Len: %s, Тип: %s",
                user_id, tostring(acc_len), type(acc_len)))
        ai_active_finish(user_id)
        return nil, "ai.bytes_invalid"
    end
    if status ~= "done" and status ~= "cancelled" and status ~= "error" then
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Некорректный статус генерации. User_ID: %d, Status: %s",
                user_id, tostring(status)))
        ai_active_finish(user_id)
        return nil, "ai.status_invalid"
    end

    local model_name = states_ai_models[model_id] or "AI"
    local req_input_bytes = type(req.input_bytes) == "number" and req.input_bytes or 0
    local req_fee = type(req.fee) == "number" and req.fee or 0
    local message_id
    local created_at
    local data_json
    local byte_fee = 0

    if status == "done" or status == "cancelled" then
        local limit_money = user_get_key(user_id, "limit_money")
        if type(limit_money) ~= "number" or limit_money ~= limit_money then
            limit_money = ai_generate_constants.min_limit_money
        end

        local input_fee = 0
        local calc_input_fee, input_err = ai_economy_cost_input(model_id, limit_money, req_input_bytes)
        if calc_input_fee then
            input_fee = calc_input_fee
        else
            logs:write("warning",
                string.format("[services/ai/generate/finalize.lua] Не удалось рассчитать плату за входные байты. User_ID: %d, Model_ID: %d, Ошибка: %s",
                    user_id, model_id, tostring(input_err)))
        end

        local output_fee = 0
        if status == "done" then
            local calc_output_fee, output_err = ai_economy_cost_output(model_id, limit_money, acc_len)
            if calc_output_fee then
                output_fee = calc_output_fee
            else
                logs:write("warning",
                    string.format("[services/ai/generate/finalize.lua] Не удалось рассчитать плату за выходные байты. User_ID: %d, Model_ID: %d, Ошибка: %s",
                        user_id, model_id, tostring(output_err)))
            end

            local ok_data, encoded_data = pcall(cjson.encode, { model_id = model_id })
            if ok_data then
                data_json = encoded_data
            else
                logs:write("warning",
                    string.format("[services/ai/generate/finalize.lua] Не удалось сериализовать метаданные сообщения. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                        user_id, conversation_id, tostring(encoded_data)))
            end
        end

        local tx_error
        local tx_detail

        local tx_callback = function ()
            local total_fee = input_fee + output_fee

            if total_fee > 0 then
                local paid, pay_err = user_pay(user_id, { money = total_fee })
                if not paid then
                    logs:write("warning",
                        string.format("[services/ai/generate/finalize.lua] Не удалось списать плату за байты. User_ID: %d, Fee: %d, Ошибка: %s",
                            user_id, total_fee, tostring(pay_err)))
                    input_fee = 0
                    output_fee = 0
                end
            end

            if status ~= "done" then
                return
            end

            local msg_id, ins_err = mail_insert_insert_message(
                conversation_id, nil, model_name, "ai", nil, body_text, data_json, ai_generate_constants.ai_expires_at)

            if not msg_id then
                tx_error = "ai.response_failed"
                tx_detail = ins_err
                error(tx_error)
            end

            if not mail_insert_mark_unread(conversation_id, user_id) then
                tx_error = "ai.response_failed"
                error(tx_error)
            end

            message_id = msg_id
            created_at = os.time()
        end

        local ok, err = transaction("services/ai/generate/finalize.lua", tx_callback)

        if not ok then
            logs:write("error",
                string.format("[services/ai/generate/finalize.lua] Не удалось сохранить ответ ИИ. User_ID: %d, Conversation_ID: %d, Статус: %s, Ошибка: %s",
                    user_id, conversation_id, status, tostring(tx_detail or tx_error or err)))
        else
            byte_fee = input_fee + output_fee

            if byte_fee > 0 then
                ws_messages.send(user_id, ws_constants.user_get_data)
            end
        end
    end

    local add_ok, add_err = ai_usage_add(user_id, 0, byte_fee, 0)
    if add_ok == false or add_err then
        logs:write("error",
            string.format("[services/ai/generate/finalize.lua] Не удалось обновить статистику трат игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(add_err)))
    end

    local spent_ok, spent_err = ai_conversation_add_spent(conversation_id, req_fee + byte_fee)
    if spent_ok == false or spent_err then
        logs:write("error",
            string.format("[services/ai/generate/finalize.lua] Не удалось обновить сумму трат диалога. Conversation_ID: %d, Ошибка: %s",
                conversation_id, tostring(spent_err)))
    end

    if status == "error" then
        logs:write("error",
            string.format("[services/ai/generate/finalize.lua] Ошибка генерации ответа ИИ. User_ID: %d, Conversation_ID: %d, Model_ID: %d, HTTP: %s, Ошибка: %s",
                user_id, conversation_id, model_id, tostring(http_status), tostring(loop_error)))
    elseif status == "cancelled" then
        logs:write("info",
            string.format("[services/ai/generate/finalize.lua] Генерация остановлена игроком. User_ID: %d, Conversation_ID: %d, Байт: %d",
                user_id, conversation_id, acc_len))
    else
        logs:write("info",
            string.format("[services/ai/generate/finalize.lua] Ответ ИИ получен. User_ID: %d, Conversation_ID: %d, Model_ID: %d, Статус: %s, Вход: %d байт, Выход: %d байт, Потрачено: %d",
                user_id, conversation_id, model_id, status, req_input_bytes, acc_len, req_fee + byte_fee))
    end

    local ai_row, row_err = ai_conversation_get_row(user_id, conversation_id)
    local push_context = context_bytes
    local push_usage_bytes
    local push_usage_limit

    if ai_row then
        local fresh_snapshot, snap_err = ai_userdata_snapshot(user_id)
        if fresh_snapshot then
            local rebuilt, rebuild_err = ai_prompt(conversation_id, user_id, ai_row.include_userdata == 1)
            if rebuilt then
                push_context = rebuilt.bytes
            else
                logs:write("warning",
                    string.format("[services/ai/generate/finalize.lua] Не удалось пересчитать контекст для пуша. User_ID: %d, Conversation_ID: %d, Код: %s",
                        user_id, conversation_id, tostring(rebuild_err)))
            end
        else
            logs:write("warning",
                string.format("[services/ai/generate/finalize.lua] Не удалось получить снимок данных игрока для пуша. User_ID: %d, Ошибка: %s",
                    user_id, tostring(snap_err)))
        end

        local usage_row, usage_err = ai_usage_get(user_id)
        if usage_row then
            local is_premium, premium_err = user_is_premium(user_id)
            local limit, limit_err = ai_usage_limit_for(is_premium)

            if is_premium == nil then
                logs:write("warning",
                    string.format("[services/ai/generate/finalize.lua] Не удалось получить статус премиума для пуша. User_ID: %d, Ошибка: %s",
                        user_id, tostring(premium_err)))
            end
            if not limit then
                logs:write("warning",
                    string.format("[services/ai/generate/finalize.lua] Не удалось получить лимит использования для пуша. User_ID: %d, Ошибка: %s",
                        user_id, tostring(limit_err)))
            else
                push_usage_bytes = usage_row.bytes
                push_usage_limit = limit
            end
        else
            logs:write("warning",
                string.format("[services/ai/generate/finalize.lua] Не удалось получить статистику использования для пуша. User_ID: %d, Ошибка: %s",
                    user_id, tostring(usage_err)))
        end
    else
        logs:write("warning",
            string.format("[services/ai/generate/finalize.lua] Не удалось получить диалог для пуша. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(row_err)))
    end

    ws_messages.send(user_id, {
        type = "ai_done",
        data = {
            conversation_id = conversation_id,
            request_id = req.id,
            status = status,
            message_id = message_id,
            body = status == "done" and #body_text > 0 and body_text or nil,
            model_id = model_id,
            context_bytes = push_context,
            spent = ai_row and ai_row.spent or nil,
            usage_bytes = push_usage_bytes,
            usage_limit = push_usage_limit,
            after_message_id = after_message_id,
            error = loop_error,
            created_at = created_at
        }
    })

    if message_id then
        mail_insert_push_mail_new(user_id, {
            conversation_id = conversation_id,
            kind = "ai",
            peer_name = nil,
            id = message_id,
            sender_id = nil,
            from_name = model_name,
            message_kind = "ai",
            subject = nil,
            body = body_text,
            data = data_json,
            created_at = created_at
        })
    end

    ai_active_finish(user_id)

    return true
end

return finalize