-- states/build/limit.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.bank] = {
    limit_money = { 60, 120, 240, 480 },
}

exports[type_id.warehouse] = {
    limit_resources = { 30, 60, 120, 240 },
}

exports[type_id.housing] = {
    limit_military = { 10, 20, 40, 80 },
}

return exports