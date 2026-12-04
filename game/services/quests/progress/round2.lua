-- game/services/quests/progress/round2.lua

local round2 = function (value)
    return math.floor(value * 100 + 0.5) / 100
end

return round2