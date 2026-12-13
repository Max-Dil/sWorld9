-- states/build/delay.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.capital] = 180
exports[type_id.logger] = 180
exports[type_id.quarry] = 180
exports[type_id.metallurgical] = 180
exports[type_id.gold] = 180
exports[type_id.bank] = 180
exports[type_id.warehouse] = 180
exports[type_id.housing] = 180
exports[type_id.fortress] = 720
exports[type_id.barracks] = 720
exports[type_id.tank] = 720
exports[type_id.gunner] = 720

return exports