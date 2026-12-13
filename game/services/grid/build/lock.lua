-- game/services/grid/build/lock.lua
local logs = require("luhtp.logs")
local build_delay = require("states.build.delay")
local grid_set_key = require("services.grid.set_key")
local delay_next_unlock_time = require("services.grid.delay.next_unlock_time")

local lock = function (x, y, build_type)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] build_type не является целым числом. build_type: %s, тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build.type_invalid"
    end

    local seconds = build_delay[build_type]

    if type(seconds) ~= "number" or seconds <= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/lock.lua] Не задана задержка разблокировки здания. x: %d, y: %d, build_type: %s",
                x, y, tostring(build_type)))
        return nil, "build.type_unknown"
    end

    local unlock_time = delay_next_unlock_time(seconds)

    local ok, err = grid_set_key(x, y, "build_timer = ?", unlock_time)
    if not ok then
        logs:write("error", string.format(
            "[services/grid/build/lock.lua] Не удалось установить блокировку. x: %d, y: %d, unlock_time: %d, ошибка: %s",
                x, y, unlock_time, tostring(err)))
        return nil, "build.lock_failed"
    end

    return true, unlock_time
end

return lock