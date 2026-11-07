-- states/resource/id_type.lua
local type_id = require("states.resource.type_id")

local exports = {}

for key, value in pairs(type_id) do
    exports[value] = key
end

return exports