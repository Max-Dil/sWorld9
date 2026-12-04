-- game/services/grid/delay/next_unlock_time.lua
local seconds = require("services.grid.delay.seconds")

local next_unlock_time = function ()
    return os.time() + seconds()
end

return next_unlock_time