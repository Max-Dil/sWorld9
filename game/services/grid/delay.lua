-- game/services/grid/delay.lua
local config = require("libs.config")

local hours = function ()
    local value = config.get_number("MOVE_DELAY_HOURS")

    if not value or value <= 0 or value % 1 ~= 0 then
        return 2
    end

    return value
end

local seconds = function ()
    return math.floor(hours() * 3600)
end

local next_unlock_time = function ()
    return os.time() + seconds()
end

local exports = {}

exports.hours = hours
exports.seconds = seconds
exports.next_unlock_time = next_unlock_time

return exports