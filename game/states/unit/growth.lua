-- states/unit/growth.lua
local type_id = require("states.unit.type_id")

local exports = {}

-- exports[type_id.militiaman]        = 0.6
exports[type_id.unit]              = 0.6
-- exports[type_id.sniper]            = 2
-- exports[type_id.spetsnaz]          = 2
exports[type_id.tank]              = 4
exports[type_id.artillery]         = 8
exports[type_id.nuclear_artillery] = 50

return exports