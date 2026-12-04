-- game/services/grid/build/limits/level_value.lua

local level_value = function (values, level)
    if level == 0 then
        return 0
    end

    return values[level]
end

return level_value