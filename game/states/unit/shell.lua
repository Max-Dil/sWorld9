-- states/unit/shell.lua (расход за одну атаку)
local type_id          = require("states.unit.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.unit] = {
    [resource_type_id.wood] = 1
}

exports[type_id.tank] = {
    [resource_type_id.iron] = 10
}

exports[type_id.artillery] = {
    [resource_type_id.gold] = 15
}

exports[type_id.nuclear_artillery] = {
    [resource_type_id.gold] = 1500
}

-- exports[type_id.militiaman] = {
--     [resource_type_id.money] = 1
-- }

-- exports[type_id.sniper] = {
--     [resource_type_id.iron] = 1
-- }

-- exports[type_id.spetsnaz] = {
--     [resource_type_id.stone] = 1
-- }

return exports