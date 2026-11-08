-- game/services/grid/cell/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local spawn_on_remove = require("services.grid.spawn.on_remove")
local transaction = require("services.transaction")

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
        local stmt, err = sqlite:prepare([[
            DELETE FROM cells
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                    tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "grid.cell_remove_failed"
            logs:write("error",
                string.format("[services/grid/cell/remove.lua] Ошибка удаления клетки. Ошибка: %s, X: %d, Y: %d",
                    tostring(sqlite:errmsg()), x, y))
            error(tx_error)
        end

        if sqlite:changes() == 0 then
            tx_error = "grid.cell_not_found"
            logs:write("warning",
                string.format("[services/grid/cell/remove.lua] Пытались удалить несуществующую клетку. X: %d, Y: %d",
                    x, y))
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
