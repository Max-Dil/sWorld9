-- game/services/ai/generate/poll_and_finalize.lua
local logs = require("luhtp.logs")
local ai_llm_execute = require("services.ai.llm.execute")
local ai_llm_parse = require("services.ai.llm.parse")
local ai_active_finish = require("services.ai.active.finish")
local ai_generate_finalize = require("services.ai.generate.finalize")

local poll_and_finalize = function (user_id, conversation_id, model_id, req, provider_parser, context_bytes, after_message_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/poll_and_finalize.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/poll_and_finalize.lua] Некорректный идентификатор диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        ai_active_finish(user_id)
        return nil, "ai.conversation_invalid"
    end
    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/poll_and_finalize.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        ai_active_finish(user_id)
        return nil, "ai.model_invalid"
    end
    if type(req) ~= "table" then
        logs:write("warning",
            string.format("[services/ai/generate/poll_and_finalize.lua] Некорректный объект запроса. User_ID: %d, Тип: %s",
                user_id, type(req)))
        ai_active_finish(user_id)
        return nil, "ai.request_failed"
    end

    local res, http_err = ai_llm_execute(req)

    local body_text = ""
    local acc_len = 0
    local status = "error"
    local loop_error
    local http_status

    if not res then
        status = "error"
        loop_error = http_err or "ai.request_failed"
    else
        http_status = res.status

        if req.cancelled then
            status = "cancelled"
        else
            local text, perr = ai_llm_parse(provider_parser, res.status, res.body)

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

    local fin_ok, fin_err = ai_generate_finalize(
        user_id, conversation_id, model_id, req, body_text, acc_len, status, loop_error, http_status, context_bytes, after_message_id)

    if not fin_ok then
        logs:write("error",
            string.format("[services/ai/generate/poll_and_finalize.lua] Не удалось завершить генерацию ответа ИИ. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(fin_err)))
        ai_active_finish(user_id)
        return nil, fin_err or "ai.response_failed"
    end

    return true
end

return poll_and_finalize