-- states/build/defend.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.fortress] = { 20, 40, 80, 160 }
exports[type_id.capital]  = { 100, 200, 400, 800, 1600, 3200 }

return exports