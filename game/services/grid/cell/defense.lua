-- game/services/grid/cell/defense.lua
local logs = require("luhtp.logs")
local grid_get_key = require("services.grid.get_key")
local build_defend = require("states.build.defend")

local defense = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/cell/defense.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/cell/defense.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local row, err = grid_get_key(x, y, "build_type, build_level, build_timer", true)

    if not row then
        logs:write("warning", string.format(
            "[services/grid/cell/defense.lua] Данные клетки не найдены. x: %d, y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "grid.cell_not_found"
    end

    local build_type = row[1]
    local build_level = row[2]
    local build_timer = row[3]

    if type(build_type) ~= "number"
        or type(build_level) ~= "number" or build_level < 1
        or type(build_timer) == "number" and build_timer > os.time() then
        return 1
    end

    local levels = build_defend[build_type]
    local value = type(levels) == "table" and levels[build_level] or nil

    if type(value) ~= "number" or value < 0 then
        return 1
    end

    return 1 + value
end

return defense