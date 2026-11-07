-- states/unit/limit.lua
local type_id = require("states.unit.type_id")

local exports = {}

exports[type_id.unit]              = 1
exports[type_id.tank]              = 6
exports[type_id.artillery]         = 10
exports[type_id.nuclear_artillery] = 100
-- exports[type_id.militiaman]        = 1
-- exports[type_id.sniper]            = 1
-- exports[type_id.spetsnaz]          = 3

return exports