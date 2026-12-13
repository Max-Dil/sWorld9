-- states/unit/price.lua
local type_id = require("states.unit.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.unit] = {
    [resource_type_id.money] = 90,
    [resource_type_id.wood] = 0,
    [resource_type_id.stone] = 0,
    [resource_type_id.iron] = 0,
    [resource_type_id.gold] = 0,
}

exports[type_id.tank] = {
    [resource_type_id.money] = 590,
    [resource_type_id.wood] = 0,
    [resource_type_id.stone] = 0,
    [resource_type_id.iron] = 590,
    [resource_type_id.gold] = 0,
}

exports[type_id.artillery] = {
    [resource_type_id.money] = 4050,
    [resource_type_id.wood] = 850,
    [resource_type_id.stone] = 450,
    [resource_type_id.iron] = 4050,
    [resource_type_id.gold] = 1050,
}

exports[type_id.nuclear_artillery] = {
    [resource_type_id.money] = 100506,
    [resource_type_id.wood] = 90506,
    [resource_type_id.stone] = 100506,
    [resource_type_id.iron] = 120506,
    [resource_type_id.gold] = 100506,
}

return exports