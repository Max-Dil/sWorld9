-- game/services/grid/build/lock.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")

local delay_hours = config.get_number("MOVE_DELAY_HOURS") or 2

local lock = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "x не является целым числом"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "y не является целым числом"
    end

    local unlock_time = os.time() + math.floor(delay_hours * 3600)

    local ok, err = grid_set_key(x, y, "build_timer = ?", unlock_time)
    if not ok then
        logs:write("error", string.format(
            "[services/grid/build/lock.lua] Не удалось установить блокировку. x: %d, y: %d, unlock_time: %d, ошибка: %s",
                x, y, unlock_time, tostring(err)))
        return nil, "Не удалось установить блокировку"
    end

    return true, unlock_time
end

return lock