-- states/build/limit.lua
local type_id = require("states.build.type_id")

local exports = {}

exports[type_id.bank] = {
    limit_money = { 500, 2000, 5000, 10000 },
}

exports[type_id.warehouse] = {
    limit_resources = { 200, 800, 2500, 7000 },
}

exports[type_id.housing] = {
    limit_military = { 15, 40, 100, 250 },
}

return exports