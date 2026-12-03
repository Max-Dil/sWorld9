-- game/services/ai/generate.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local cjson = require("cjson")
local transaction = require("services.transaction")
local llm = require("services.ai.llm")
local prompt = require("services.ai.prompt")
local userdata_mod = require("services.ai.userdata")
local ai_economy_cost_request = require("services.ai.economy.cost_request")
local ai_economy_cost_input = require("services.ai.economy.cost_input")
local ai_economy_cost_output = require("services.ai.economy.cost_output")
local usage = require("services.ai.usage")
local ai_active_start = require("services.ai.active.start")
local ai_active_get = require("services.ai.active.get")
local ai_active_finish = require("services.ai.active.finish")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_conversation_add_spent = require("services.ai.conversation.add_spent")
local ai_config_get = require("services.ai.config.get")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local mail_insert = require("services.mail.insert")
local push_messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local states_provider = require("states.ai.provider")
local states_models = require("states.ai.models")
local states_limit = require("states.ai.limit")

local AI_EXPIRES_AT = 4102444800
local LIMIT_BODY = "Your daily AI context limit is exhausted. Upgrade to premium to continue chatting today."
local LIMIT_BODY_IP = "The daily AI limit for your network is exhausted. Please try again tomorrow."

local insert_limit_message = function (user_id, conversation_id, model_id, limit_type)
    local model_name = states_models[model_id] or "AI"
    local is_ip = limit_type == "ip"
    local body = is_ip and LIMIT_BODY_IP or LIMIT_BODY

    local data = { limit = true, model_id = model_id }

    if is_ip then
        data.limit_type = "ip"
    end

    local ok_data, data_json = pcall(cjson.encode, data)

    if not ok_data then
        data_json = nil
    end

    local tx_error
    local message_id
    local created_at

    local tx_callback = function ()
        local msg_id, ins_err = mail_insert.insert_message(
            conversation_id, nil, model_name, "ai", nil, LIMIT_BODY, data_json, AI_EXPIRES_AT)

        if not msg_id then
            tx_error = "ai.limit_failed"
            error(tx_error)
        end

        if not mail_insert.mark_unread(conversation_id, user_id) then
            tx_error = "ai.limit_failed"
            error(tx_error)
        end

        message_id = msg_id
        created_at = os.time()
    end

    local ok, err = transaction("services/ai/generate.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/ai/generate.lua] Не удалось вставить сообщение об исчерпании лимита. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(tx_error or err)))
        return nil
    end

    mail_insert.push_mail_new(user_id, {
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

    logs:write("info", string.format(
        "[services/ai/generate.lua] Дневной лимит ИИ исчерпан. user_id: %d, conversation_id: %d, тип: %s",
            user_id, conversation_id, is_ip and "ip" or "user"))

    return message_id, created_at
end

local check_daily_limit = function (user_id, conversation_id, model_id, ip)
    local usage_row, usage_err = usage.get(user_id)

    if not usage_row then
        return nil, usage_err
    end

    local is_premium = user_get_key(user_id, "is_premium") == 1
    local limit = usage.limit_for(is_premium)

    if usage_row.bytes >= limit then
        local message_id, created_at = insert_limit_message(user_id, conversation_id, model_id)

        return true, {
            message_id = message_id,
            created_at = created_at
        }
    end

    if ip ~= "unknown" and usage.is_valid_ip(ip) then
        local ip_bytes, ip_err = usage.get_ip(ip)

        if not ip_bytes then
            return nil, ip_err
        end

        if ip_bytes >= states_limit.daily_ip then
            local message_id, created_at = insert_limit_message(user_id, conversation_id, model_id, "ip")

            return true, {
                message_id = message_id,
                created_at = created_at
            }
        end
    end

    return false
end

local charge_request_fee = function (user_id, model_id, input_bytes, ip)
    local limit_money = user_get_key(user_id, "limit_money")

    if type(limit_money) ~= "number" then
        limit_money = 1
    end

    local fee, fee_err = ai_economy_cost_request(model_id, limit_money)

    if not fee then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Не удалось рассчитать плату за запрос. user_id: %d, model_id: %s, ошибка: %s",
                user_id, tostring(model_id), tostring(fee_err)))
        return nil, fee_err or "ai.cost_failed"
    end

    if fee <= 0 then
        fee = 0
    end

    if fee > 0 then
        local paid, pay_err = user_pay(user_id, { money = fee })

        if not paid then
            logs:write("warning", string.format(
                "[services/ai/generate.lua] Не удалось списать плату за запрос. user_id: %d, fee: %d, ошибка: %s",
                    user_id, fee, tostring(pay_err)))
            return nil, pay_err or "ai.cost_failed"
        end

        push_messages.send(user_id, ws_constants.user_get_data)
    end

    usage.add(user_id, input_bytes, fee, 1)

    if usage.is_valid_ip(ip) then
        usage.add_ip(ip, input_bytes)
    else
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Не удалось определить ip для учёта лимита. user_id: %d, ip: %s",
                user_id, tostring(ip)))
    end

    logs:write("info", string.format(
        "[services/ai/generate.lua] Списана плата за запрос. user_id: %d, model_id: %d, fee: %d, вход: %d байт",
            user_id, model_id, fee, input_bytes))

    return fee
end

local finalize = function (user_id, conversation_id, model_id, req, body_text, acc_len, status, loop_error, http_status, context_bytes, after_message_id)
    local model_name = states_models[model_id] or "AI"
    local message_id = nil
    local created_at = nil
    local byte_fee = 0

    if status == "done" or status == "cancelled" then
        local limit_money = user_get_key(user_id, "limit_money")

        if type(limit_money) ~= "number" then
            limit_money = 1
        end

        local input_fee, input_err = ai_economy_cost_input(model_id, limit_money, req.input_bytes)
        if not input_fee then
            logs:write("warning", string.format(
                "[services/ai/generate.lua] Не удалось рассчитать плату за входные байты. user_id: %d, модель: %d, ошибка: %s",
                    user_id, model_id, tostring(input_err)))
            input_fee = 0
        end
        local output_fee, output_err = 0, nil

        if status == "done" then
            output_fee, output_err = ai_economy_cost_output(model_id, limit_money, acc_len)
            if not output_fee then
                logs:write("warning", string.format(
                    "[services/ai/generate.lua] Не удалось рассчитать плату за выходные байты. user_id: %d, модель: %d, ошибка: %s",
                        user_id, model_id, tostring(output_err)))
                output_fee = 0
            end
        end

        local ok_data, data_json

        if status == "done" then
            ok_data, data_json = pcall(cjson.encode, { model_id = model_id })

            if not ok_data then
                data_json = nil
            end
        end

        local tx_error

        local tx_callback = function ()
            local total_fee = input_fee + output_fee

            if total_fee > 0 then
                local paid, pay_err = user_pay(user_id, { money = total_fee })

                if not paid then
                    logs:write("warning", string.format(
                        "[services/ai/generate.lua] Не удалось списать плату за байты. user_id: %d, fee: %d, ошибка: %s",
                            user_id, total_fee, tostring(pay_err)))
                    input_fee = 0
                    output_fee = 0
                end
            end

            if status ~= "done" then
                return
            end

            local msg_id, ins_err = mail_insert.insert_message(
                conversation_id, nil, model_name, "ai", nil, body_text, data_json, AI_EXPIRES_AT)

            if not msg_id then
                tx_error = "ai.response_failed"
                error(tx_error)
            end

            if not mail_insert.mark_unread(conversation_id, user_id) then
                tx_error = "ai.response_failed"
                error(tx_error)
            end

            message_id = msg_id
            created_at = os.time()
        end

        local ok, err = transaction("services/ai/generate.lua", tx_callback)

        if not ok then
            logs:write("error", string.format(
                "[services/ai/generate.lua] Не удалось сохранить ответ ИИ. user_id: %d, conversation_id: %d, статус: %s, ошибка: %s",
                    user_id, conversation_id, tostring(status), tostring(tx_error or err)))
        else
            byte_fee = input_fee + output_fee

            if byte_fee > 0 then
                push_messages.send(user_id, ws_constants.user_get_data)
            end
        end
    end

    usage.add(user_id, 0, byte_fee, 0)
    ai_conversation_add_spent(conversation_id, req.fee + byte_fee)

    if status == "error" then
        logs:write("error", string.format(
            "[services/ai/generate.lua] Ошибка генерации ответа ИИ. user_id: %d, conversation_id: %d, модель: %d, http: %s, ошибка: %s",
                user_id, conversation_id, model_id, tostring(http_status), tostring(loop_error)))
    elseif status == "cancelled" then
        logs:write("info", string.format(
            "[services/ai/generate.lua] Генерация остановлена игроком. user_id: %d, conversation_id: %d, байт: %d",
                user_id, conversation_id, acc_len))
    else
        logs:write("info", string.format(
            "[services/ai/generate.lua] Ответ ИИ получен. user_id: %d, conversation_id: %d, модель: %d, статус: %s, вход: %d байт, выход: %d байт, потрачено: %d",
                user_id, conversation_id, model_id, tostring(status), req.input_bytes, acc_len, req.fee + byte_fee))
    end

    local ai_row = ai_conversation_get_row(user_id, conversation_id)
    local push_context = context_bytes
    local push_usage_bytes = nil
    local push_usage_limit = nil

    if ai_row then
        local fresh_snapshot = userdata_mod(user_id)

        if fresh_snapshot then
            local rebuilt, rebuild_err = prompt.build(conversation_id, user_id, ai_row.include_userdata == 1, fresh_snapshot)

            if rebuilt then
                push_context = rebuilt.bytes
            else
                logs:write("warning", string.format(
                    "[services/ai/generate.lua] Не удалось пересчитать контекст для пуша. user_id: %d, conversation_id: %d, код: %s",
                        user_id, conversation_id, tostring(rebuild_err)))
            end
        end

        local usage_row = usage.get(user_id)

        if usage_row then
            local is_premium = user_get_key(user_id, "is_premium") == 1
            push_usage_bytes = usage_row.bytes
            push_usage_limit = usage.limit_for(is_premium)
        end
    end

    push_messages.send(user_id, {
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
        local ok_push, data_push = pcall(cjson.encode, { model_id = model_id })

        mail_insert.push_mail_new(user_id, {
            conversation_id = conversation_id,
            kind = "ai",
            peer_name = nil,
            id = message_id,
            sender_id = nil,
            from_name = model_name,
            message_kind = "ai",
            subject = nil,
            body = body_text,
            data = ok_push and data_push or nil,
            created_at = created_at
        })
    end

    ai_active_finish(user_id)
end

local poll_and_finalize = function (user_id, conversation_id, model_id, req, provider_parser, context_bytes, after_message_id)
    local res, http_err = llm.execute(req)

    local body_text = ""
    local acc_len = 0
    local status
    local loop_error = nil
    local http_status = nil

    if not res then
        status = "error"
        loop_error = http_err or "ai.request_failed"
    else
        http_status = res.status

        if req.cancelled then
            status = "cancelled"
        else
            local text, perr = llm.parse(provider_parser, res.status, res.body)

            if perr then
                status = "error"
                loop_error = perr
            elseif type(text) ~= "string" or text == "" then
                status = "error"
                loop_error = "ai.empty_response"
            else
                status = "done"
                body_text = text
                acc_len = #text
            end
        end
    end

    finalize(user_id, conversation_id, model_id, req, body_text, acc_len, status, loop_error, http_status, context_bytes, after_message_id)
end

local run = function (user_id, conversation_id, model_id, after_message_id, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    local ai_row, row_err = ai_conversation_get_row(user_id, conversation_id)

    if not ai_row then
        return nil, row_err
    end

    model_id = ai_row.model_id

    local model_info = states_provider[model_id]

    if not model_info then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Неизвестная модель диалога. conversation_id: %d, model_id: %d",
                conversation_id, model_id))
        return nil, "ai.model_invalid"
    end

    local provider = ai_config_get(model_info.provider)

    if not provider then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Провайдер не настроен в .env. модель: %d, провайдер: %s",
                model_id, tostring(model_info.provider)))
        return nil, "ai.provider_missing"
    end

    if ai_active_get(user_id) then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] У игрока уже выполняется ИИ-запрос. user_id: %d", user_id))
        return nil, "ai.busy"
    end

    local snapshot, snap_err = userdata_mod(user_id)

    if not snapshot then
        return nil, snap_err
    end

    local include_userdata = ai_row.include_userdata == 1
    local built, build_err = prompt.build(conversation_id, user_id, include_userdata, snapshot)

    if not built or #built.messages == 0 then
        logs:write("warning", string.format(
            "[services/ai/generate.lua] Пустой промт. user_id: %d, conversation_id: %d, ошибка: %s",
                user_id, conversation_id, tostring(build_err or "messages_empty")))
        return nil, build_err or "ai.prompt_failed"
    end

    local req, start_err = llm.start(provider, model_info.model, built.system, built.messages)

    if not req then
        return nil, start_err
    end

    req.conversation_id = conversation_id
    req.input_bytes = built.bytes

    if not ai_active_start(user_id, req) then
        return nil, "ai.busy"
    end

    local fee, fee_err = charge_request_fee(user_id, model_id, built.bytes, ip)

    if not fee then
        ai_active_finish(user_id)
        return nil, fee_err
    end

    req.fee = fee

    luhtp.spawn(function ()
        local ok, err = pcall(poll_and_finalize, user_id, conversation_id, model_id, req, provider.parser, built.bytes, after_message_id)

        if not ok then
            logs:write("error", string.format(
                "[services/ai/generate.lua] Критическая ошибка запроса. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conversation_id, tostring(err)))
            ai_active_finish(user_id)
        end
    end)

    logs:write("info", string.format(
        "[services/ai/generate.lua] Генерация запущена. user_id: %d, conversation_id: %d, model_id: %d, req_id: %s, байт промта: %d",
            user_id, conversation_id, model_id, tostring(req.id), built.bytes))

    return {
        request_id = req.id,
        context_bytes = built.bytes
    }
end

local exports = {}

exports.run = run
exports.check_daily_limit = check_daily_limit
exports.AI_EXPIRES_AT = AI_EXPIRES_AT

return exports