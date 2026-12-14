-- states/unit/growth.lua
local type_id = require("states.unit.type_id")

local exports = {}

exports[type_id.unit] = 1
exports[type_id.tank] = 1
exports[type_id.artillery] = 1
exports[type_id.nuclear_artillery] = 1

return exports