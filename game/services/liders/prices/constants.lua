-- game/services/liders/prices/constants.lua
local cost_value = require("services.liders.prices.cost_value")
local build_price = require("states.build.price")
local unit_price = require("states.unit.price")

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

exports.build_values = build_values
exports.unit_values = unit_values

return exports