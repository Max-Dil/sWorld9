-- game/services/tick/seconds.lua
local config = require("libs.config")

local default_seconds = 180
local seconds_per_minute = 60

local seconds = function ()
    local value = config.get_number("TICK_INTERVAL_MINUTES")

    if not value or value <= 0 or value % 1 ~= 0 then
        return default_seconds
    end

    return value * seconds_per_minute
end

return seconds