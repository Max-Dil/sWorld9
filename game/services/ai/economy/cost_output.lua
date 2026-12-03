-- game/services/ai/economy/cost_output.lua
local states_ai_price = require("states.ai.price")
local economy_constants = require("services.ai.economy.constants")
local logs = require("luhtp.logs")

local cost_output = function (model_id, limit_money, bytes)
    if (type(model_id) ~= "string" or model_id == "") and type(model_id) ~= "number" then
        logs:write("warning",
            string.format("[services/ai/economy/cost_output.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        return nil, "ai.model_id_invalid"
    end
    if type(limit_money) ~= "number" or limit_money ~= limit_money then
        logs:write("warning",
            string.format("[services/ai/economy/cost_output.lua] Лимит денег должен быть числом. Limit_Money: %s, Тип: %s",
                tostring(limit_money), type(limit_money)))
        return nil, "ai.limit_money_invalid"
    end
    if type(bytes) ~= "number" or bytes ~= bytes or bytes < 0 then
        logs:write("warning",
            string.format("[services/ai/economy/cost_output.lua] Размер выходных данных должен быть неотрицательным числом. Bytes: %s, Тип: %s",
                tostring(bytes), type(bytes)))
        return nil, "ai.bytes_invalid"
    end

    local price = states_ai_price[model_id]
    if type(price) ~= "table" then
        logs:write("error",
            string.format("[services/ai/economy/cost_output.lua] Не найдена конфигурация цен для модели. Model_ID: %s",
                tostring(model_id)))
        return nil, "ai.price_not_found"
    end
    if type(price.output) ~= "number" or price.output <= 0 then
        logs:write("error",
            string.format("[services/ai/economy/cost_output.lua] Некорректная цена выходных данных для модели. Model_ID: %s, Price: %s",
                tostring(model_id), tostring(price.output)))
        return nil, "ai.price_invalid"
    end

    if bytes == 0 then
        return 0
    end

    local base_money = limit_money
    if base_money < economy_constants.min_base_money then
        base_money = economy_constants.min_base_money
    end

    return math.ceil(base_money * price.output / economy_constants.percent_divisor * bytes / economy_constants.bytes_divisor)
end

return cost_output