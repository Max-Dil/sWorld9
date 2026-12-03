-- game/services/ai/generate/charge_request_fee.lua
local logs = require("luhtp.logs")
local ai_economy_cost_request = require("services.ai.economy.cost_request")
local ai_usage_add = require("services.ai.usage.add")
local ai_usage_is_valid_ip = require("services.ai.usage.is_valid_ip")
local ai_usage_add_ip = require("services.ai.usage.add_ip")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local ws_messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local ai_generate_constants = require("services.ai.generate.constants")

local charge_request_fee = function (user_id, model_id, input_bytes, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Некорректный идентификатор игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end
    if type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        return nil, "ai.model_invalid"
    end
    if type(input_bytes) ~= "number" or input_bytes ~= input_bytes or input_bytes < 0 or input_bytes % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Некорректный размер входных данных. Input_Bytes: %s, Тип: %s",
                tostring(input_bytes), type(input_bytes)))
        return nil, "ai.bytes_invalid"
    end
    if ip ~= nil and type(ip) ~= "string" then
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Некорректный IP адрес. IP: %s, Тип: %s",
                tostring(ip), type(ip)))
        return nil, "ai.ip_invalid"
    end

    local limit_money = user_get_key(user_id, "limit_money")
    if type(limit_money) ~= "number" or limit_money ~= limit_money then
        limit_money = ai_generate_constants.min_limit_money
    end

    local fee, fee_err = ai_economy_cost_request(model_id, limit_money)
    if not fee then
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Не удалось рассчитать плату за запрос. User_ID: %d, Model_ID: %d, Ошибка: %s",
                user_id, model_id, tostring(fee_err)))
        return nil, fee_err or "ai.cost_failed"
    end

    if fee < 0 then
        fee = 0
    end

    if fee > 0 then
        local paid, pay_err = user_pay(user_id, { money = fee })
        if not paid then
            logs:write("warning",
                string.format("[services/ai/generate/charge_request_fee.lua] Не удалось списать плату за запрос. User_ID: %d, Fee: %d, Ошибка: %s",
                    user_id, fee, tostring(pay_err)))
            return nil, pay_err or "ai.cost_failed"
        end

        ws_messages.send(user_id, ws_constants.user_get_data)
    end

    local add_ok, add_err = ai_usage_add(user_id, input_bytes, fee, 1)
    if add_ok == false or add_err then
        logs:write("error",
            string.format("[services/ai/generate/charge_request_fee.lua] Не удалось обновить статистику использования игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(add_err)))
    end

    if ip and ai_usage_is_valid_ip(ip) then
        local ip_ok, ip_err = ai_usage_add_ip(ip, input_bytes)
        if ip_ok == false or ip_err then
            logs:write("error",
                string.format("[services/ai/generate/charge_request_fee.lua] Не удалось обновить статистику использования по IP. User_ID: %d, IP: %s, Ошибка: %s",
                    user_id, ip, tostring(ip_err)))
        end
    else
        logs:write("warning",
            string.format("[services/ai/generate/charge_request_fee.lua] Не удалось определить IP для учета лимита. User_ID: %d, IP: %s",
                user_id, tostring(ip)))
    end

    logs:write("info",
        string.format("[services/ai/generate/charge_request_fee.lua] Списана плата за запрос. User_ID: %d, Model_ID: %d, Fee: %d, Вход: %d байт",
            user_id, model_id, fee, input_bytes))

    return fee
end

return charge_request_fee