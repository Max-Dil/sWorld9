-- game/services/ai/economy/cost_request.lua
local states_ai_price = require("states.ai.price")
local economy_constants = require("services.ai.economy.constants")
local logs = require("luhtp.logs")

local cost_request = function (model_id, limit_money)
    if (type(model_id) ~= "string" or model_id == "") and type(model_id) ~= "number" then
        logs:write("warning",
            string.format("[services/ai/economy/cost_request.lua] Некорректный идентификатор модели. Model_ID: %s, Тип: %s",
                tostring(model_id), type(model_id)))
        return nil, "ai.model_id_invalid"
    end
    if type(limit_money) ~= "number" or limit_money ~= limit_money then
        logs:write("warning",
            string.format("[services/ai/economy/cost_request.lua] Лимит денег должен быть числом. Limit_Money: %s, Тип: %s",
                tostring(limit_money), type(limit_money)))
        return nil, "ai.limit_money_invalid"
    end

    local price = states_ai_price[model_id]
    if type(price) ~= "table" then
        logs:write("error",
            string.format("[services/ai/economy/cost_request.lua] Не найдена конфигурация цен для модели. Model_ID: %s",
                tostring(model_id)))
        return nil, "ai.price_not_found"
    end
    if type(price.request) ~= "number" or price.request <= 0 then
        logs:write("error",
            string.format("[services/ai/economy/cost_request.lua] Некорректная цена запроса для модели. Model_ID: %s, Price: %s",
                tostring(model_id), tostring(price.request)))
        return nil, "ai.price_invalid"
    end

    local base_money = limit_money
    if base_money < economy_constants.min_base_money then
        base_money = economy_constants.min_base_money
    end

    return math.ceil(base_money * price.request / economy_constants.percent_divisor)
end

return cost_request