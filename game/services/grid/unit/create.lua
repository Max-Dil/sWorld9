-- game/services/grid/unit/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local unit_get = require("services.grid.unit.get")
local unit_id_type = require("states.unit.id_type")
local transaction = require("services.transaction")

local create = function (x, y, army_type, army_count, user_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end
    if type(army_type) ~= "number" or army_type % 1 ~= 0 or army_type <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Тип армии должен быть положительным целым числом. army_type: %s, Тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "unit.army_type_invalid"
    end
    if type(army_count) ~= "number" or army_count <= 0 or army_count % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Количество юнитов должно быть положительным целым числом. army_count: %s, Тип: %s",
                tostring(army_count), type(army_count)))
        return nil, "unit.count_invalid"
    end
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] id игрока должен быть положительным целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local is_cell_exists = cell_check(x, y)

    if not is_cell_exists then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Попытка создать армию на несуществующей клетке. X: %d, Y: %d",
                x, y))
        return nil, "grid.cell_not_found"
    end

    local unit_name = unit_id_type[army_type]

    if not unit_name then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Неизвестный тип армии. army_type: %d",
                army_type))
        return nil, "unit.army_type_unknown"
    end

    local existing = unit_get(x, y)
    local is_merge = false
    local final_count = army_count

    if existing then
        if existing.army_id ~= user_id or existing.army_type ~= army_type then
            logs:write("warning",
                string.format("[services/grid/unit/create.lua] На этой клетке уже есть чужая или другого типа армия. X: %d, Y: %d, owner: %s, type: %s",
                    x, y, tostring(existing.army_id), tostring(existing.army_type)))
            return nil, "unit.army_exists"
        end

        is_merge = true
        final_count = existing.army_count + army_count
    end

    local count_col = "count_" .. unit_name

    local tx_error
    local tx_callback = function ()
        local stmt, err = sqlite:prepare("UPDATE cells SET army_id = ?, army_type = ?, army_count = ? WHERE x = ? AND y = ?;")

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка подготовки запроса создания армии. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(user_id, army_type, final_count, x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "unit.create_failed"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка создания армии. X: %d, Y: %d, army_type: %d, army_count: %f, user_id: %d, ошибка: %s",
                    x, y, army_type, final_count, user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local ok, err = sqlite:execute(
            string.format("UPDATE users SET %s = %s + ? WHERE id = ?;", count_col, count_col),
            army_count, user_id)

        if ok ~= sqlite.DONE then
            tx_error = "Ошибка обновления счётчика юнитов"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка обновления счётчика юнитов. user_id: %d, колонка: %s, army_count: %f, ошибка: %s",
                    user_id, count_col, army_count, tostring(err) or tostring(sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/grid/unit/create.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/unit/create.lua] Ошибка создания армии. Ошибка: %s, X: %d, Y: %d, army_type: %d, army_count: %f, user_id: %d",
                message, x, y, army_type, army_count, user_id))

        return nil, "unit.create_failed"
    end

    logs:write("info",
        string.format("[services/grid/unit/create.lua] %s армия. X: %d, Y: %d, army_type: %d, army_count: %f, final_count: %f, user_id: %d",
            is_merge and "Дополнена" or "Создана", x, y, army_type, army_count, final_count, user_id))

    return true
end

return create