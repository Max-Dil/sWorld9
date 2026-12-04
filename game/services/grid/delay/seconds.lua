-- game/services/grid/delay/seconds.lua
local hours = require("services.grid.delay.hours")

local seconds = function ()
    return math.floor(hours() * 3600)
end

return seconds