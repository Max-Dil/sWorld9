-- game/services/liders/prices.lua
local resource_price = require("states.resource.price")
local build_price = require("states.build.price")
local unit_price = require("states.unit.price")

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

local build_values = {}

for build_type, levels in pairs(build_price) do
    build_values[build_type] = {}

    for level, cost in pairs(levels) do
        build_values[build_type][level] = cost_value(cost)
    end
end

local unit_values = {}

for unit_type, cost in pairs(unit_price) do
    unit_values[unit_type] = cost_value(cost)
end

local exports = {}

exports.cost_value = cost_value
exports.build_values = build_values
exports.unit_values = unit_values

return exports