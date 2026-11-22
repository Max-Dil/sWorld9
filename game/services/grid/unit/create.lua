-- game/services/grid/unit/create.lua
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local unit_get = require("services.grid.unit.get")
local unit_fields = require("services.grid.unit.fields")
local unit_limit = require("states.unit.limit")
local transaction = require("services.transaction")
local grid_set_key = require("services.grid.set_key")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local squads_check_add = require("services.user.squads").check_add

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
    if type(army_type) ~= "number" or army_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Тип армии должен быть целым числом. army_type: %s, Тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "unit.army_type_invalid"
    end
    if type(army_count) ~= "number" or army_count % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Количество юнитов должно быть целым числом. army_count: %s, Тип: %s",
                tostring(army_count), type(army_count)))
        return nil, "unit.count_invalid"
    end
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] id игрока должен быть целым числом. user_id: %s, Тип: %s",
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

    local count_col = unit_fields.columns[army_type]

    if not count_col then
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

    local unit_space = unit_limit[army_type]

    if type(unit_space) ~= "number" or unit_space <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/create.lua] Не задано военное место для типа юнита. army_type: %d",
                army_type))
        return nil, "unit.army_type_unknown"
    end

    local need_space = army_count * unit_space

    local tx_error
    local tx_callback = function ()
        if not is_merge then
            local ok_squads, squads_err = squads_check_add(user_id)

            if not ok_squads then
                tx_error = squads_err or "unit.squads_limit"
                logs:write("warning",
                    string.format("[services/grid/unit/create.lua] Лимит отрядов не позволяет создать новый отряд. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(squads_err)))
                error(tx_error)
            end
        end

        local ok_set, set_err = grid_set_key(x, y, "army_id = ?, army_type = ?, army_count = ?",
            { user_id, army_type, final_count })

        if not ok_set then
            tx_error = set_err or "unit.create_failed"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка создания армии. X: %d, Y: %d, army_type: %d, army_count: %f, user_id: %d, ошибка: %s",
                    x, y, army_type, final_count, user_id, tostring(set_err)))
            error(tx_error)
        end

        local current, get_err = user_get_key(user_id, count_col)

        if not current then
            tx_error = get_err or "Ошибка получения счётчика юнитов"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка получения счётчика юнитов. user_id: %d, колонка: %s, ошибка: %s",
                    user_id, count_col, tostring(get_err)))
            error(tx_error)
        end

        local ok_count, count_err = user_set_key(user_id, unit_fields.set[army_type], current + army_count)

        if not ok_count then
            tx_error = count_err or "Ошибка обновления счётчика юнитов"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка обновления счётчика юнитов. user_id: %d, колонка: %s, army_count: %f, ошибка: %s",
                    user_id, count_col, army_count, tostring(count_err)))
            error(tx_error)
        end

        local current_military, mil_get_err = user_get_key(user_id, "military")

        if not current_military then
            tx_error = mil_get_err or "Ошибка получения занятого военного места"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка получения занятого военного места. user_id: %d, ошибка: %s",
                    user_id, tostring(mil_get_err)))
            error(tx_error)
        end

        local new_military = current_military + need_space
        if new_military < 0 then new_military = 0 end

        local ok_military, mil_set_err = user_set_key(user_id, "military = ?", new_military)

        if not ok_military then
            tx_error = mil_set_err or "Ошибка обновления занятого военного места"
            logs:write("error",
                string.format("[services/grid/unit/create.lua] Ошибка обновления занятого военного места. user_id: %d, new_military: %d, ошибка: %s",
                    user_id, new_military, tostring(mil_set_err)))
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