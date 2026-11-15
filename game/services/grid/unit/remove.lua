-- game/services/grid/unit/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local unit_check = require("services.grid.unit.check")
local transaction = require("services.transaction")
local unit_id_type = require("states.unit.id_type")
local unit_limit = require("states.unit.limit")
local user_set_key = require("services.user.set_key")

local remove = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local is_unit_exists = unit_check(x, y)

    if not is_unit_exists then
        logs:write("warning",
            string.format("[services/grid/unit/remove.lua] Пытались удалить несуществующую армию. X: %d, Y: %d",
                x, y))
        return nil, "unit.army_not_found"
    end

    local tx_error
    local tx_callback = function ()
        local user_id, army_type, army_count

        do
            local stmt, err = sqlite:prepare("SELECT army_id, army_type, army_count FROM cells WHERE x = ? AND y = ?;")

            if not stmt then
                tx_error = "common.prepare_failed"
                logs:write("error",
                    string.format("[services/grid/unit/remove.lua] Ошибка подготовки запроса на получение данных армии. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end

            stmt:bind_values(x, y)

            local res = stmt:step()

            if res == sqlite.ROW then
                user_id = stmt:get_value(0)
                army_type = stmt:get_value(1)
                army_count = stmt:get_value(2)
            end
        end

        local stmt, err = sqlite:prepare([[
            UPDATE cells
            SET army_id = NULL, army_type = NULL, army_count = NULL
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/unit/remove.lua] Ошибка подготовки запроса удаления армии. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "unit.remove_failed"
            logs:write("error",
                string.format("[services/grid/unit/remove.lua] Ошибка удаления армии. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local unit_name = army_type and unit_id_type[army_type]

        if user_id and unit_name and army_count then
            local count_col = "count_" .. unit_name

            local ok, err = user_set_key(user_id,
                string.format("%s = %s - ?", count_col, count_col),
                    army_count)

            if not ok then
                tx_error = "Ошибка обновления счётчика юнитов"
                logs:write("error",
                    string.format("[services/grid/unit/remove.lua] Ошибка обновления счётчика юнитов. user_id: %d, колонка: %s, army_count: %f, ошибка: %s",
                        user_id, count_col, army_count, tostring(err)))
                error(tx_error)
            end

            local unit_space = unit_limit[army_type]

            if type(unit_space) == "number" and unit_space > 0 then
                local freed_space = math.floor(army_count * unit_space)

                local ok_military, mil_err = user_set_key(user_id,
                    "military = MAX(military - ?, 0)", freed_space)

                if not ok_military then
                    tx_error = "Ошибка обновления занятого военного места"
                    logs:write("error",
                        string.format("[services/grid/unit/remove.lua] Ошибка обновления занятого военного места. user_id: %d, freed_space: %d, ошибка: %s",
                            user_id, freed_space, tostring(mil_err)))
                    error(tx_error)
                end
            end
        end
    end

    local ok, err = transaction("services/grid/unit/remove.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/unit/remove.lua] Ошибка удаления армии. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, "unit.remove_failed"
    end

    logs:write("info",
        string.format("[services/grid/unit/remove.lua] Удалена армия. X: %d, Y: %d",
            x, y))

    return true
end

return remove