-- states/unit/stat.lua
local type_id = require("states.unit.type_id")

local unit = {
    hp       = 1,
    damage   = 1,
    move     = 3,
    distance = 1
}

local tank = {
    hp       = 20,
    damage   = 20,
    move     = 2,
    distance = 2
}

local artillery = {
    hp           = 20,
    damage       = 100,
    move         = 1,
    distance     = 4,
    build_damage = 1
}

local nuclear_artillery = {
    hp       = 200,
    move     = 1,
    distance = 5
}

-- local militiaman = {
--     hp       = 1,
--     move     = 1,
--     damage   = 1,
--     distance = 1
-- }

-- local sniper = {
--     hp       = 1,
--     damage   = 1,
--     distance = 4,
--     move     = 1
-- }

-- local spetsnaz = {
--     hp       = 10,
--     move     = 2,
--     damage   = 0.2,
--     distance = 1
-- }

local exports = {}

exports[type_id.unit]              = unit
exports[type_id.tank]              = tank
exports[type_id.artillery]         = artillery
exports[type_id.nuclear_artillery] = nuclear_artillery
-- exports[type_id.militiaman]        = militiaman
-- exports[type_id.sniper]            = sniper
-- exports[type_id.spetsnaz]          = spetsnaz

return exports