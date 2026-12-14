-- states/build/growth.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.logger] = 1
exports[type_id.quarry] = 1
exports[type_id.metallurgical] = 1
exports[type_id.gold] = 1
exports[type_id.bank] = 1
exports[type_id.warehouse] = 1
exports[type_id.housing] = 1
exports[type_id.fortress] = 1
exports[type_id.barracks] = 1
exports[type_id.tank] = 1
exports[type_id.gunner] = 1

return exports