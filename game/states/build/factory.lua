-- states/build/factory.lua
local type_id = require("states.build.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.logger] = {
    [resource_type_id.wood] = { 9, 18, 36, 72 }
}

exports[type_id.quarry] = {
    [resource_type_id.stone] = { 6, 12, 24, 43 }
}

exports[type_id.metallurgical] = {
    [resource_type_id.iron] = { 4, 8, 16, 32 }
}

exports[type_id.gold] = {
    [resource_type_id.gold] = { 2, 5, 10, 20 }
}

return exports