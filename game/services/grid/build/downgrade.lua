-- game/services/grid/build/downgrade.lua
local logs = require("luhtp.logs")
local build_get = require("services.grid.build.get")
local build_remove = require("services.grid.build.remove")
local build_type_id = require("states.build.type_id")
local transaction = require("services.transaction")
local grid_set_key = require("services.grid.set_key")
local build_limits_diff = require("services.grid.build.limits.diff")

local downgrade = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/downgrade.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/downgrade.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local build_data, get_err = build_get(x, y)
    if not build_data then
        logs:write("warning",
            string.format("[services/grid/build/downgrade.lua] Пытались ухудшить несуществующее здание. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(get_err)))
        return nil, "build.not_found"
    end

    if build_data.build_type == build_type_id.capital then
        logs:write("warning",
            string.format("[services/grid/build/downgrade.lua] Мэрию нельзя ухудшить. X: %d, Y: %d",
                x, y))
        return nil, "build.capital_protected"
    end

    if build_data.build_level <= 1 then
        local ok_remove, remove_err = build_remove(x, y)
        if not ok_remove then
            logs:write("error",
                string.format("[services/grid/build/downgrade.lua] Ошибка удаления здания при ухудшении с 1 уровня. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(remove_err)))
            return nil, remove_err or "build.downgrade_failed"
        end

        logs:write("info",
            string.format("[services/grid/build/downgrade.lua] Здание удалено при ухудшении с 1 уровня. X: %d, Y: %d",
                x, y))

        return true
    end

    local user_id = build_data.user_id
    local build_type = build_data.build_type
    local build_level = build_data.build_level
    local new_level = build_level - 1

    local tx_error
    local tx_callback = function ()
        local ok, err = grid_set_key(x, y, "build_level = ?", new_level)

        if not ok then
            tx_error = "build.downgrade_failed"
            logs:write("error",
                string.format("[services/grid/build/downgrade.lua] Ошибка ухудшения здания. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(err)))
            error(tx_error)
        end

        local ok_limits, limits_err = build_limits_diff("services/grid/build/downgrade.lua", user_id, build_type, build_level, new_level)

        if not ok_limits then
            tx_error = limits_err
            error(tx_error)
        end
    end

    local ok, err = transaction("services/grid/build/downgrade.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/downgrade.lua] Ошибка ухудшения здания. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, tx_error or "build.downgrade_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/downgrade.lua] Ухудшено здание. X: %d, Y: %d",
            x, y))

    return true
end

return downgrade