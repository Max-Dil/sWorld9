-- states/resource/recovery.lua
local type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.wood]  = 15
exports[type_id.stone] = 15
exports[type_id.iron]  = 10
exports[type_id.gold]  = 5

return exports