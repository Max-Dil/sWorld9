-- game/services/grid/build/fields/constants.lua
local build_id_type = require("states.build.id_type")

local columns = {}
local set = {}
local add = {}
local sub = {}

for build_type, name in pairs(build_id_type) do
    local column = "count_build_" .. name
    columns[build_type] = column
    set[build_type] = column .. " = ?"
    add[build_type] = column .. " = " .. column .. " + ?"
    sub[build_type] = column .. " = " .. column .. " - 1"
end

local exports = {}

exports.columns = columns
exports.set = set
exports.add = add
exports.sub = sub

return exports