-- states/build/growth.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.logger]        = 5
exports[type_id.quarry]        = 5
exports[type_id.metallurgical] = 6
exports[type_id.gold]          = 8
exports[type_id.bank]          = 15
exports[type_id.warehouse]     = 12
exports[type_id.housing]       = 8
exports[type_id.fortress]      = 6
exports[type_id.barracks]      = 25
exports[type_id.tank]          = 30
exports[type_id.gunner]        = 40

return exports