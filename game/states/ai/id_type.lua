-- states/ai/id_type.lua
local type_id = require("states.ai.type_id")

local exports = {}

for key, value in pairs(type_id) do
    exports[value] = key
end

return exports