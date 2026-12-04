-- game/services/grid/build/limits/diff.lua
local limit_config = require("states.build.limit")
local apply = require("services.grid.build.limits.apply")
local level_value = require("services.grid.build.limits.level_value")

local diff = function (scope, user_id, build_type, old_level, new_level)
    local info = limit_config[build_type]
    local deltas = {}

    if info then
        for limit_key, values in pairs(info) do
            local old_val = level_value(values, old_level)
            local new_val = level_value(values, new_level)

            if old_val and new_val then
                deltas[limit_key] = new_val - old_val
            end
        end
    end

    return apply(scope, user_id, build_type, deltas)
end

return diff