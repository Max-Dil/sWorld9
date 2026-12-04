-- game/services/clans/progress/scale.lua

local scale = function (level)
    if type(level) ~= "number" or level % 1 ~= 0 or level < 0 then
        return 1
    end
    return math.floor(2 ^ level)
end

return scale