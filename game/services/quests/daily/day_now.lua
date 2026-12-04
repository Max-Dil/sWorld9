-- game/services/quests/daily/day_now.lua

local day_now = function ()
    return tonumber(os.date("%Y%m%d"))
end

return day_now