-- game/services/grid/unit/fields/constants.lua
local unit_id_type = require("states.unit.id_type")

local columns = {}
local set = {}
local add = {}
local sub = {}
local sub_max = {}

for unit_type, name in pairs(unit_id_type) do
    local column = "count_" .. name
    columns[unit_type] = column
    set[unit_type] = column .. " = ?"
    add[unit_type] = column .. " = " .. column .. " + ?"
    sub[unit_type] = column .. " = " .. column .. " - ?"
    sub_max[unit_type] = column .. " = MAX(" .. column .. " - ?, 0)"
end

local exports = {}

exports.columns = columns
exports.set = set
exports.add = add
exports.sub = sub
exports.sub_max = sub_max

return exports