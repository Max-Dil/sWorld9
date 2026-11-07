-- states/resource/price.lua
local type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.money] = 1
exports[type_id.wood]  = 1
exports[type_id.stone] = 1.5
exports[type_id.iron]  = 2.5
exports[type_id.gold]  = 5

return exports