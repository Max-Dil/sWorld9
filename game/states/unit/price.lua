-- states/unit/price.lua
local type_id          = require("states.unit.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.unit] = {
    [resource_type_id.money] = 20,
    [resource_type_id.wood]  = 20,
    [resource_type_id.stone] = 0,
    [resource_type_id.iron]  = 0,
    [resource_type_id.gold]  = 0,
}

exports[type_id.tank] = {
    [resource_type_id.money] = 160,
    [resource_type_id.wood]  = 0,
    [resource_type_id.stone] = 35,
    [resource_type_id.iron]  = 160,
    [resource_type_id.gold]  = 0,
}

exports[type_id.artillery] = {
    [resource_type_id.money] = 1000,
    [resource_type_id.wood]  = 250,
    [resource_type_id.stone] = 150,
    [resource_type_id.iron]  = 1000,
    [resource_type_id.gold]  = 300,
}

exports[type_id.nuclear_artillery] = {
    [resource_type_id.money] = 8500,
    [resource_type_id.wood]  = 8000,
    [resource_type_id.stone] = 8500,
    [resource_type_id.iron]  = 10000,
    [resource_type_id.gold]  = 8500,
}

-- exports[type_id.militiaman] = {
--     [resource_type_id.money] = 35,
--     [resource_type_id.wood]  = 0,
--     [resource_type_id.stone] = 0,
--     [resource_type_id.iron]  = 0,
--     [resource_type_id.gold]  = 0,
-- }

-- exports[type_id.sniper] = {
--     [resource_type_id.money] = 50,
--     [resource_type_id.wood]  = 10,
--     [resource_type_id.stone] = 0,
--     [resource_type_id.iron]  = 25,
--     [resource_type_id.gold]  = 0,
-- }

-- exports[type_id.spetsnaz] = {
--     [resource_type_id.money] = 70,
--     [resource_type_id.wood]  = 0,
--     [resource_type_id.stone] = 50,
--     [resource_type_id.iron]  = 10,
--     [resource_type_id.gold]  = 0,
-- }

return exports