-- game/services/grid/cell/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local spawn_on_remove = require("services.grid.spawn.on_remove")
local transaction = require("services.transaction")
local build_check = require("services.grid.build.check")
local build_remove = require("services.grid.build.remove")
local unit_id_type = require("states.unit.id_type")

local remove = function (x, y)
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
        local sel_stmt, sel_err = sqlite:prepare(
            "SELECT user_id, army_id, army_type, army_count FROM cells WHERE x = ? AND y = ?;")

        if not sel_stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка подготовки запроса чтения клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(sel_err)))
            error(tx_error)
        end

        sel_stmt:bind_values(x, y)

        local sel_res = sel_stmt:step()

        if sel_res ~= sqlite.ROW then
            tx_error = "grid.cell_not_found"
            logs:write("warning",
                string.format("[services/grid/cell/remove.lua] Пытались удалить несуществующую клетку. X: %d, Y: %d",
                    x, y))
            error(tx_error)
        end

        local user_id    = sel_stmt:get_value(0)
        local army_id    = sel_stmt:get_value(1)
        local army_type  = sel_stmt:get_value(2)
        local army_count = sel_stmt:get_value(3)

        local has_build = build_check(x, y)
        if has_build then
            local ok_build, build_err = build_remove(x, y)
            if not ok_build then
                tx_error = "build.remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка удаления здания с клетки. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(build_err)))
                error(tx_error)
            end
        end

        if army_id and army_type and army_count and army_count > 0 then
            local unit_name = unit_id_type[army_type]
            if unit_name then
                local count_col = "count_" .. unit_name

                local ok_unit, unit_err = sqlite:execute(
                    string.format("UPDATE users SET %s = MAX(%s - ?, 0) WHERE id = ?;",
                        count_col, count_col),
                    army_count, army_id)

                if ok_unit ~= sqlite.DONE then
                    tx_error = "unit.remove_failed"
                    logs:write("error",
                        string.format("[services/grid/cell/remove.lua] Ошибка обновления счётчика юнитов. army_id: %d, колонка: %s, army_count: %f, ошибка: %s",
                            army_id, count_col, army_count, tostring(unit_err) or tostring(sqlite:errmsg())))
                    error(tx_error)
                end
            end
        end

        if user_id then
            local ok_cells, cells_err = sqlite:execute(
                "UPDATE users SET count_cells = MAX(count_cells - 1, 0) WHERE id = ?;", user_id)

            if ok_cells ~= sqlite.DONE then
                tx_error = "grid.cell_remove_failed"
                logs:write("error",
                    string.format("[services/grid/cell/remove.lua] Ошибка обновления счётчика клеток. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(cells_err) or tostring(sqlite:errmsg())))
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