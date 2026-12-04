-- game/services/grid/cell/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local spawn_on_remove = require("services.grid.spawn.on_remove")
local transaction = require("services.transaction")
local build_check = require("services.grid.build.check")
local build_demolish = require("services.grid.build.demolish")
local unit_fields = require("services.grid.unit.fields.constants")
local unit_limit = require("states.unit.limit")
local squads_sub = require("services.user.squads.sub")
local squads_bump_limit = require("services.user.squads.bump_limit")
local grid_get_key = require("services.grid.get_key")
local cell_check = require("services.grid.cell.check")
local neutral_id = require("states.grid.neutral").id

local remove = function (x, y, actor_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local tx_error
    local tx_callback = function ()
        local cell_exists = cell_check(x, y)

        if not cell_exists then
            tx_error = "grid.cell_not_found"
            logs:write("warning",
                string.format("[services/grid/cell/remove.lua] Пытались удалить несуществующую клетку. X: %d, Y: %d",
                    x, y))
            error(tx_error)
        end

        local row, err = grid_get_key(x, y, "user_id, army_id, army_type, army_count, invader_id", true)

        if not row then
            tx_error = "grid.cell_remove_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка удаления клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        local user_id = row[1]
        local army_id = row[2]
        local army_type = row[3]
        local army_count = row[4]
        local invader_id = row[5]

        local has_build = build_check(x, y)
        if has_build then
            local ok_build, build_err = build_demolish(x, y, actor_id)
            if not ok_build then
                tx_error = "build.demolish_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка сноса здания с клетки. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(build_err)))
                error(tx_error)
            end
        end

        if army_id and army_type and army_count and army_count > 0 then
            local count_col = unit_fields.columns[army_type]
            if count_col then
                local ok_unit, unit_err = sqlite:execute("UPDATE users SET " .. unit_fields.sub_max[army_type] .. " WHERE id = ?;", army_count, army_id)

                if ok_unit ~= sqlite.DONE then
                    tx_error = "unit.remove_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/remove.lua] Ошибка обновления счётчика юнитов. army_id: %d, колонка: %s, army_count: %f, ошибка: %s",
                            army_id, count_col, army_count, tostring(unit_err) or tostring(sqlite:errmsg())))
                    error(tx_error)
                end

                local unit_space = unit_limit[army_type]

                if type(unit_space) == "number" and unit_space > 0 then
                    local freed_space = army_count * unit_space

                    local ok_military, mil_err = sqlite:execute("UPDATE users SET military = MAX(military - ?, 0) WHERE id = ?;", freed_space, army_id)

                    if ok_military ~= sqlite.DONE then
                        tx_error = "unit.remove_failed"
                        logs:write("error",
                            string.format("[services/grid/cell/remove.lua] Ошибка обновления занятого военного места. army_id: %d, freed_space: %s, ошибка: %s",
                                army_id, freed_space, tostring(mil_err) or tostring(sqlite:errmsg())))
                        error(tx_error)
                    end
                end
            end

            local ok_squads, squads_err = squads_sub(army_id)

            if not ok_squads then
                tx_error = "user.update_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка уменьшения счётчика отрядов. army_id: %d, X: %d, Y: %d, ошибка: %s",
                        army_id, x, y, tostring(squads_err)))
                error(tx_error)
            end
        end

        if type(user_id) == "number" and user_id % 1 == 0 and user_id ~= neutral_id then
            local ok_cells, cells_err = sqlite:execute("UPDATE users SET count_cells = MAX(count_cells - 1, 0) WHERE id = ?;", user_id)

            if ok_cells ~= sqlite.DONE then
                tx_error = "grid.cell_remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка обновления счётчика клеток. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(cells_err) or tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local ok_limit, limit_err = squads_bump_limit(user_id)

            if not ok_limit then
                tx_error = "grid.cell_remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка пересчёта лимита отрядов. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(limit_err)))
                error(tx_error)
            end
        end

        if type(invader_id) == "number" then
            local ok_captured, captured_err = sqlite:execute("UPDATE users SET captured_territories = MAX(captured_territories - 1, 0) WHERE id = ?;", invader_id)

            if ok_captured ~= sqlite.DONE then
                tx_error = "grid.cell_remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка обновления счётчика захваченных клеток. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                        invader_id, x, y, tostring(captured_err) or tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local ok_limit, limit_err = squads_bump_limit(invader_id)

            if not ok_limit then
                tx_error = "grid.cell_remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка пересчёта лимита отрядов захватчика. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                        invader_id, x, y, tostring(limit_err)))
                error(tx_error)
            end
        end

        local del_stmt, del_err = sqlite:prepare("DELETE FROM cells WHERE x = ? AND y = ?;")

        if not del_stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка подготовки запроса удаления клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(del_err)))
            error(tx_error)
        end

        del_stmt:bind_values(x, y)

        local del_res = del_stmt:step()

        if del_res ~= sqlite.DONE then
            tx_error = "grid.cell_remove_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка удаления клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local ok_spawn, spawn_err = spawn_on_remove(x, y)

        if not ok_spawn then
            tx_error = "grid.spawn_update_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка пересчёта мест спавна после удаления клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(spawn_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/grid/cell/remove.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/cell/remove.lua] Ошибка удаления клетки. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/cell/remove.lua] Удалена клетка. X: %d, Y: %d",
            x, y))

    return true
end

return remove