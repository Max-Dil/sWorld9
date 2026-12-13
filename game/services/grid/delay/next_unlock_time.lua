-- game/services/grid/delay/next_unlock_time.lua
local logs = require("luhtp.logs")
local seconds = require("services.grid.delay.seconds")

local next_unlock_time = function (delay)
    if delay == nil then
        return os.time() + seconds()
    end

    if type(delay) ~= "number" or delay <= 0 or delay % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/delay/next_unlock_time.lua] Некорректная задержка разблокировки. delay: %s, тип: %s",
                tostring(delay), type(delay)))
        return os.time() + seconds()
    end

    return os.time() + delay
end

return next_unlock_time