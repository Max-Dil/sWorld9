-- game/services/grid/remove.lua
local cell_remove = require("services.grid.cell.remove")
local cell_check = require("services.grid.cell.check")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local build_demolish = require("services.grid.build.demolish")
local build_type_id = require("states.build.type_id")
local unit_check = require("services.grid.unit.check")
local unit_remove = require("services.grid.unit.remove")
local transaction = require("services.transaction")
local logs = require("luhtp.logs")

local remove = function (x, y, actor_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local cell_exists = cell_check(x, y)

    if not cell_exists then
        logs:write("warning",
            string.format("[services/grid/remove.lua] Клетка не найдена. X: %d, Y: %d",
                x, y))
        return nil, "grid.cell_not_found"
    end

    local tx_error
    local tx_callback = function ()
        local city_exists = city_check(x, y)

        if city_exists then
            local ok, err = city_remove(x, y)

            if not ok then
                tx_error = err
                error(err)
            end
        end

        local build_exists = build_check(x, y)

        if build_exists then
            local build_data, build_err = build_get(x, y)

            if not build_data and build_err and build_err ~= "build.not_found" then
                tx_error = build_err
                error(tx_error)
            end

            if build_data and build_data.build_type == build_type_id.capital then
                tx_error = "grid.cell_remove_failed"
                logs:write("warning",
                    string.format("[services/grid/remove.lua] На клетке стоит Мерия, удаление клетки запрещено. X: %d, Y: %d",
                        x, y))
                error(tx_error)
            end

            local ok, err = build_demolish(x, y, actor_id)

            if not ok then
                tx_error = err
                error(err)
            end
        end

        local unit_exists = unit_check(x, y)

        if unit_exists then
            local ok, err = unit_remove(x, y)

            if not ok then
                tx_error = err
                error(err)
            end
        end

        local ok, err = cell_remove(x, y)

        if not ok then
            tx_error = err
            error(err)
        end
    end

    local ok, err = transaction("services/grid/remove.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error", string.format(
            "[services/grid/remove.lua] Ошибка при удалении клетки. X: %d, Y: %d, ошибка: %s",
                x, y, message))

        return nil, tx_error or "grid.cell_remove_failed"
    end

    return true
end

return remove