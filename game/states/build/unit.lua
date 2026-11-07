-- states/build/unit.lua
local type_id      = require("states.build.type_id")
local unit_type_id = require("states.unit.type_id")

local exports = {}

-- exports[type_id.barracks] = {
--     [unit_type_id.militiaman] = { 5, 10, 20, 40 },
--     [unit_type_id.unit]       = { 0, 5,  10, 20 },
--     [unit_type_id.spetsnaz]   = { 0, 0,  5,  10 },
--     [unit_type_id.sniper]     = { 0, 0,  0,  5  },
-- }

-- exports[type_id.tank] = {
--     [unit_type_id.tank] = { 1, 2, 3, 5 },
-- }

-- exports[type_id.gunner] = {
--     [unit_type_id.sniper]            = { 1, 2, 3, 4 },
--     [unit_type_id.artillery]         = { 0, 1, 2, 3 },
--     [unit_type_id.nuclear_artillery] = { 0, 0, 1, 2 },
-- }

exports[type_id.barracks] = {
    [unit_type_id.unit] = { 5, 10, 20, 40 },
}

exports[type_id.tank] = {
    [unit_type_id.tank] = { 1, 2, 3, 5 },
}

exports[type_id.gunner] = {
    [unit_type_id.artillery]         = { 1, 2, 3, 4 },
    [unit_type_id.nuclear_artillery] = { 0, 0, 1, 2 },
}

return exports