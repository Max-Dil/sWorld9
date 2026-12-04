-- game/services/grid/cell/neutralize.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_set_key = require("services.user.set_key")
local squads_sub = require("services.user.squads.sub")
local squads_bump_limit = require("services.user.squads.bump_limit")
local build_fields = require("services.grid.build.fields.constants")
local build_limits_diff = require("services.grid.build.limits.diff")
local build_type_id = require("states.build.type_id")
local unit_fields = require("services.grid.unit.fields.constants")
local unit_limit = require("states.unit.limit")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local neutral_id = require("states.grid.neutral").id

local clear_army = function (x, y)
    return grid_set_key(x, y, "army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL")
end

local neutralize = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/neutralize.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/neutralize.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local tx_error
    local invader_id = nil
    local owner_id = nil

    local ok, err = transaction("services/grid/cell/neutralize.lua", function()
        local row, row_err = grid_get_key(x, y, "user_id, invader_id, army_id, army_type, army_count, build_type, build_level", true)

        if not row then
            tx_error = row_err or "grid.cell_data_not_found"
            logs:write("error",
                string.format("[services/grid/cell/neutralize.lua] Ошибка получения данных клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(row_err)))
            error(tx_error)
        end

        local owner = row[1]
        local cell_invader_id = row[2]
        local army_id = row[3]
        local army_type = row[4]
        local army_count = row[5]
        local build_type = row[6]
        local build_level = row[7]

        if type(owner) ~= "number" or owner % 1 ~= 0 or owner == neutral_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[services/grid/cell/neutralize.lua] Клетка не имеет владельца. X: %d, Y: %d, user_id: %s",
                    x, y, tostring(owner)))
            error(tx_error)
        end

        owner_id = owner

        if army_id == owner then
            if type(army_type) == "number" and type(army_count) == "number" and army_count > 0 then
                local count_col = unit_fields.columns[army_type]

                if count_col then
                    local res = sqlite:execute("UPDATE users SET " .. unit_fields.sub_max[army_type] .. " WHERE id = ?;", army_count, owner)

                    if res ~= sqlite.DONE then
                        tx_error = "unit.remove_failed"
                        logs:write("error",
                            string.format("[services/grid/cell/neutralize.lua] Ошибка обновления счётчика юнитов. owner: %d, X: %d, Y: %d, army_count: %f, ошибка: %s",
                                owner, x, y, army_count, tostring(sqlite:errmsg())))
                        error(tx_error)
                    end

                    local unit_space = unit_limit[army_type]

                    if type(unit_space) == "number" and unit_space > 0 then
                        local freed_space = army_count * unit_space

                        local res_military = sqlite:execute("UPDATE users SET military = MAX(military - ?, 0) WHERE id = ?;", freed_space, owner)

                        if res_military ~= sqlite.DONE then
                            tx_error = "unit.remove_failed"
                            logs:write("error",
                                string.format("[services/grid/cell/neutralize.lua] Ошибка обновления занятого военного места. owner: %d, X: %d, Y: %d, freed_space: %s, ошибка: %s",
                                    owner, x, y, tostring(freed_space), tostring(sqlite:errmsg())))
                            error(tx_error)
                        end
                    end
                end

                local ok_squads, squads_err = squads_sub(owner)

                if not ok_squads then
                    tx_error = squads_err or "user.update_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/neutralize.lua] Ошибка уменьшения счётчика отрядов. owner: %d, X: %d, Y: %d, ошибка: %s",
                            owner, x, y, tostring(squads_err)))
                    error(tx_error)
                end
            end

            local ok_army, army_err = clear_army(x, y)

            if not ok_army then
                tx_error = army_err or "grid.update_failed"
                logs:write("error",
                    string.format("[services/grid/cell/neutralize.lua] Ошибка очистки армии клетки. owner: %d, X: %d, Y: %d, ошибка: %s",
                        owner, x, y, tostring(army_err)))
                error(tx_error)
            end
        end

        if type(cell_invader_id) == "number" and cell_invader_id % 1 == 0 and cell_invader_id ~= owner then
            local res = sqlite:execute("UPDATE users SET captured_territories = MAX(captured_territories - 1, 0) WHERE id = ?;", cell_invader_id)

            if res ~= sqlite.DONE then
                tx_error = "user.update_failed"
                logs:write("error",
                    string.format("[services/grid/cell/neutralize.lua] Ошибка уменьшения счётчика захваченных клеток. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                        cell_invader_id, x, y, tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local ok_limit, limit_err = squads_bump_limit(cell_invader_id)

            if not ok_limit then
                tx_error = limit_err or "user.update_failed"
                logs:write("error",
                    string.format("[services/grid/cell/neutralize.lua] Ошибка пересчёта лимита отрядов захватчика. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                        cell_invader_id, x, y, tostring(limit_err)))
                error(tx_error)
            end

            invader_id = cell_invader_id
        end

        if type(build_type) == "number" then
            local count_col = build_fields.columns[build_type]

            if count_col then
                local ok_build, build_err = user_set_key(owner, build_fields.sub[build_type])

                if not ok_build then
                    tx_error = build_err or "user.update_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/neutralize.lua] Ошибка обновления счётчика зданий. owner: %d, X: %d, Y: %d, build_type: %d, ошибка: %s",
                            owner, x, y, build_type, tostring(build_err)))
                    error(tx_error)
                end
            end

            if type(build_level) == "number" then
                local ok_limits, limits_err = build_limits_diff("services/grid/cell/neutralize.lua", owner, build_type, build_level, 0)

                if not ok_limits then
                    tx_error = limits_err or "user.update_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/neutralize.lua] Ошибка пересчёта лимитов здания. owner: %d, X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                            owner, x, y, build_type, build_level, tostring(limits_err)))
                    error(tx_error)
                end
            end

            if build_type == build_type_id.capital then
                if city_check(x, y) then
                    local ok_city, city_err = city_remove(x, y)

                    if not ok_city then
                        tx_error = city_err or "city.remove_failed"
                        logs:write("error",
                            string.format("[services/grid/cell/neutralize.lua] Ошибка удаления города с клетки Мерии. owner: %d, X: %d, Y: %d, ошибка: %s",
                                owner, x, y, tostring(city_err)))
                        error(tx_error)
                    end
                end

                local res_capital = sqlite:execute("UPDATE users SET capital_X = NULL, capital_Y = NULL WHERE id = ? AND capital_X = ? AND capital_Y = ?;", owner, x, y)

                if res_capital ~= sqlite.DONE then
                    tx_error = "user.update_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/neutralize.lua] Ошибка очистки координат Мерии. owner: %d, X: %d, Y: %d, ошибка: %s",
                            owner, x, y, tostring(sqlite:errmsg())))
                    error(tx_error)
                end
            end
        end

        local ok_cell, cell_err = grid_set_key(x, y, "user_id = ?, invader_id = NULL, build_type = NULL, build_level = NULL, build_timer = NULL", { neutral_id })

        if not ok_cell then
            tx_error = cell_err or "grid.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/neutralize.lua] Ошибка очистки владельца клетки. owner: %d, X: %d, Y: %d, ошибка: %s",
                    owner, x, y, tostring(cell_err)))
            error(tx_error)
        end

        local ok_cells, cells_err = user_set_key(owner, "count_cells = MAX(count_cells - 1, 0)")

        if not ok_cells then
            tx_error = cells_err or "user.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/neutralize.lua] Ошибка обновления счётчика клеток. owner: %d, X: %d, Y: %d, ошибка: %s",
                    owner, x, y, tostring(cells_err)))
            error(tx_error)
        end

        local ok_owner_limit, owner_limit_err = squads_bump_limit(owner)

        if not ok_owner_limit then
            tx_error = owner_limit_err or "user.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/neutralize.lua] Ошибка пересчёта лимита отрядов владельца. owner: %d, X: %d, Y: %d, ошибка: %s",
                    owner, x, y, tostring(owner_limit_err)))
            error(tx_error)
        end
    end)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("error",
            string.format("[services/grid/cell/neutralize.lua] Нейтрализация клетки не выполнена. X: %d, Y: %d, ошибка: %s",
                x, y, message))
        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/cell/neutralize.lua] Клетка стала нейтральной. X: %d, Y: %d, owner: %d, invader_id: %s",
            x, y, owner_id, tostring(invader_id)))

    return true, invader_id
end

return neutralize