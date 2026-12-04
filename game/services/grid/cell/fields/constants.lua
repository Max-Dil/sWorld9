-- game/services/grid/cell/fields/constants.lua
local resource_id_type = require("states.resource.id_type")

local columns = {}
local set = {}
local add = {}
local sub = {}

for resource_id, name in pairs(resource_id_type) do
    if name ~= "money" then
        columns[resource_id] = name
        set[resource_id] = name .. " = ?"
        add[resource_id] = name .. " = " .. name .. " + ?"
        sub[resource_id] = name .. " = " .. name .. " - ?"
    end
end

local exports = {}

exports.columns = columns
exports.set = set
exports.add = add
exports.sub = sub

return exports