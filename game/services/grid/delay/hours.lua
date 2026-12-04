-- game/services/grid/delay/hours.lua
local config = require("libs.config")

local hours = function ()
    local value = config.get_number("MOVE_DELAY_HOURS")

    if not value or value <= 0 or value % 1 ~= 0 then
        return 2
    end

    return value
end

return hours