-- game/services/ai/generate/run.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local ai_llm_start = require("services.ai.llm.start")
local ai_prompt = require("services.ai.prompt")
local ai_userdata_snapshot = require("services.ai.userdata.snapshot")
local ai_active_start = require("services.ai.active.start")
local ai_active_get = require("services.ai.active.get")
local ai_active_finish = require("services.ai.active.finish")
local ai_conversation_get_row = require("services.ai.conversation.get_row")
local ai_config_get = require("services.ai.config.get")
local states_ai_provider = require("states.ai.provider")
local ai_generate_charge_request_fee = require("services.ai.generate.charge_request_fee")
local ai_generate_poll_and_finalize = require("services.ai.generate.poll_and_finalize")

local run = function (user_id, conversation_id, _, after_message_id, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Некорректный идентификатор диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "ai.conversation_invalid"
    end
    if after_message_id ~= nil and (type(after_message_id) ~= "number" or after_message_id % 1 ~= 0) then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Некорректный идентификатор предыдущего сообщения. After_Message_ID: %s, Тип: %s",
                tostring(after_message_id), type(after_message_id)))
        return nil, "ai.message_id_invalid"
    end
    if ip ~= nil and type(ip) ~= "string" then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Некорректный IP адрес. IP: %s, Тип: %s",
                tostring(ip), type(ip)))
        return nil, "ai.ip_invalid"
    end

    local ai_row, row_err = ai_conversation_get_row(user_id, conversation_id)
    if not ai_row then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Не удалось получить диалог ИИ. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(row_err)))
        return nil, row_err or "ai.conversation_invalid"
    end

    local model_id = ai_row.model_id
    local model_info = states_ai_provider[model_id]
    if not model_info then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Неизвестная модель диалога. Conversation_ID: %d, Model_ID: %s",
                conversation_id, tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    local provider = ai_config_get(model_info.provider)
    if not provider then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Провайдер не настроен в .env. Model_ID: %d, Провайдер: %s",
                model_id, tostring(model_info.provider)))
        return nil, "ai.provider_missing"
    end

    if ai_active_get(user_id) then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] У игрока уже выполняется ИИ-запрос. User_ID: %d",
                user_id))
        return nil, "ai.busy"
    end

    local snapshot, snap_err = ai_userdata_snapshot(user_id)
    if not snapshot then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Не удалось получить данные игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(snap_err)))
        return nil, snap_err or "ai.prompt_failed"
    end

    local include_userdata = ai_row.include_userdata == 1
    local built, build_err = ai_prompt(conversation_id, user_id, include_userdata)
    if not built or #built.messages == 0 then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Пустой промт. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(build_err or "messages_empty")))
        return nil, build_err or "ai.prompt_failed"
    end

    local req, start_err = ai_llm_start(provider, model_info.model, built.system, built.messages)
    if not req then
        logs:write("error",
            string.format("[services/ai/generate/run.lua] Не удалось создать запрос к LLM. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(start_err)))
        return nil, start_err or "ai.request_failed"
    end

    req.conversation_id = conversation_id
    req.input_bytes = built.bytes

    if not ai_active_start(user_id, req) then
        logs:write("warning",
            string.format("[services/ai/generate/run.lua] Не удалось зарегистрировать активный ИИ-запрос. User_ID: %d",
                user_id))
        return nil, "ai.busy"
    end

    local fee, fee_err = ai_generate_charge_request_fee(user_id, model_id, built.bytes, ip)
    if not fee then
        ai_active_finish(user_id)
        return nil, fee_err
    end

    req.fee = fee

    luhtp.spawn(function ()
        local ok, err = pcall(ai_generate_poll_and_finalize, user_id, conversation_id, model_id, req, provider.parser, built.bytes, after_message_id)
        if not ok then
            logs:write("error",
                string.format("[services/ai/generate/run.lua] Критическая ошибка запроса. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                    user_id, conversation_id, tostring(err)))
            ai_active_finish(user_id)
        end
    end)

    logs:write("info",
        string.format("[services/ai/generate/run.lua] Генерация запущена. User_ID: %d, Conversation_ID: %d, Model_ID: %d, Req_ID: %s, Байт промта: %d",
            user_id, conversation_id, model_id, tostring(req.id), built.bytes))

    return {
        request_id = req.id,
        context_bytes = built.bytes
    }
end

return run