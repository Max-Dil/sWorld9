-- game/services/grid/build/unlock.lua
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")

local unlock = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/unlock.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "x не является целым числом"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/build/unlock.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "y не является целым числом"
    end

    local ok, err = grid_set_key(x, y, "build_timer = ?", nil)
    if not ok then
        logs:write("error", string.format(
            "[services/grid/build/unlock.lua] Не удалось снять блокировку. x: %d, y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "Не удалось снять блокировку"
    end

    return true
end

return unlock