-- game/services/ai/economy.lua
local states_price = require("states.ai.price")

local base_money = function (limit_money)
    if type(limit_money) ~= "number" or limit_money < 1 then
        return 1
    end

    return limit_money
end

local cost_request = function (model_id, limit_money)
    local price = states_price[model_id]

    if not price or type(price.request) ~= "number" or price.request <= 0 then
        return nil
    end

    return math.ceil(base_money(limit_money) * price.request / 100)
end

local cost_input = function (model_id, limit_money, bytes)
    local price = states_price[model_id]

    if not price or type(price.input) ~= "number" or price.input <= 0 then
        return nil
    end

    if type(bytes) ~= "number" or bytes <= 0 then
        return 0
    end

    return math.ceil(base_money(limit_money) * price.input / 100 * bytes / 1000)
end

local cost_output = function (model_id, limit_money, bytes)
    local price = states_price[model_id]

    if not price or type(price.output) ~= "number" or price.output <= 0 then
        return nil
    end

    if type(bytes) ~= "number" or bytes <= 0 then
        return 0
    end

    return math.ceil(base_money(limit_money) * price.output / 100 * bytes / 1000)
end

local exports = {}

exports.cost_request = cost_request
exports.cost_input = cost_input
exports.cost_output = cost_output

return exports