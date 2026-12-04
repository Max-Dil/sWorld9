-- game/services/liders/prices/cost_value.lua
local resource_price = require("states.resource.price")

local cost_value = function (cost)
    if type(cost) ~= "table" then
        return 0
    end

    local total = 0

    for resource_id, price in pairs(resource_price) do
        local amount = cost[resource_id]

        if type(amount) == "number" and amount > 0
            and type(price) == "number" and price > 0 then
            total = total + amount * price
        end
    end

    return total
end

return cost_value