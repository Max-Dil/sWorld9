-- game/services/grid/unit/lock.lua
local logs = require("luhtp.logs")
local unit_delay = require("states.unit.delay")
local grid_set_key = require("services.grid.set_key")
local delay_next_unlock_time = require("services.grid.delay.next_unlock_time")

local lock = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/lock.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/lock.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local unlock_time = delay_next_unlock_time(unit_delay.seconds)

    local ok, err = grid_set_key(x, y, "unit_timer = ?", unlock_time)
    if not ok then
        logs:write("error", string.format(
            "[services/grid/unit/lock.lua] Не удалось установить блокировку. x: %d, y: %d, unlock_time: %d, ошибка: %s",
                x, y, unlock_time, tostring(err)))
        return nil, "unit.lock_failed"
    end

    return true, unlock_time
end

return lock