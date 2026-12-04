-- game/services/grid/build/limits/add.lua
local limit_config = require("states.build.limit")
local apply = require("services.grid.build.limits.apply")

local add = function (scope, user_id, build_type, build_level)
    local info = limit_config[build_type]
    local deltas = {}

    if info then
        for limit_key, values in pairs(info) do
            deltas[limit_key] = values[build_level] or 0
        end
    end

    return apply(scope, user_id, build_type, deltas)
end

return add