-- game/services/liders/prices.lua
local resource_price = require("states.resource.price")
local resource_type_id = require("states.resource.type_id")
local build_price = require("states.build.price")
local unit_price = require("states.unit.price")

local RESOURCES = {
    resource_type_id.money,
    resource_type_id.wood,
    resource_type_id.stone,
    resource_type_id.iron,
    resource_type_id.gold
} -- TODO: сделать обход по states id_type или type_id а не создавать новую таблицу

local cost_value = function (cost)
    if type(cost) ~= "table" then
        return 0
    end

    local total = 0

    for i = 1, #RESOURCES do
        local resource_id = RESOURCES[i]
        local amount = cost[resource_id]
        local price = resource_price[resource_id]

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