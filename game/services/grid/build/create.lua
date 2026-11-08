-- game/services/grid/build/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local build_check = require("services.grid.build.check")
local build_id_type = require("states.build.id_type")
local transaction = require("services.transaction")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local limit_config = require("states.build.limit")
local defend_config = require("states.build.defend")
local defend_increase = require("services.grid.defend.increase")

local create = function (x, y, build_type, build_level)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 or build_type <= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Тип здания должен быть положительным целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build_type должен быть положительным целым числом"
    end
    if type(build_level) ~= "number" or build_level % 1 ~= 0 or build_level <= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Уровень здания должен быть положительным целым числом. build_level: %s, Тип: %s",
                tostring(build_level), type(build_level)))
        return nil, "build_level должен быть положительным целым числом"
    end

    local is_cell_exists = cell_check(x, y)

    if not is_cell_exists then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Попытка создать здание на несуществующей клетке. X: %d, Y: %d",
                x, y))
        return nil, "Клетка не найдена"
    end

    local is_build_exists = build_check(x, y)

    if is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] На этой клетке уже есть здание. X: %d, Y: %d",
                x, y))
        return nil, "На этой клетке уже существует здание"
    end

    local build_name = build_id_type[build_type]

    if not build_name then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "Неизвестный тип здания"
    end

    local count_col = "count_build_" .. build_name

    local tx_error
    local tx_callback = function ()
        local user_id

        do
            local stmt, err = sqlite:prepare("SELECT user_id FROM cells WHERE x = ? AND y = ?;")

            if not stmt then
                tx_error = "Ошибка подготовки запроса бд"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка подготовки запроса на получение user_id. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end

            stmt:bind_values(x, y)

            local res = stmt:step()

            if res == sqlite.ROW then
                user_id = stmt:get_value(0)
            end
        end

        local stmt, err = sqlite:prepare([[
            UPDATE cells
            SET build_type = ?, build_level = ?
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "Ошибка подготовки запроса бд"
            logs:write("error",
                string.format("[services/grid/build/create.lua] Ошибка подготовки запроса создания здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(build_type, build_level, x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "Ошибка создания здания"
            logs:write("error",
                string.format("[services/grid/build/create.lua] Ошибка создания здания. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local defend_values = defend_config[build_type]
        if defend_values then
            local defend_boost = defend_values[build_level]
            if defend_boost then
                local ok_def, def_err = defend_increase(x, y, defend_boost)
                if not ok_def then
                    tx_error = "Ошибка повышения защиты клетки"
                    logs:write("error",
                        string.format("[services/grid/build/create.lua] Ошибка повышения защиты клетки. X: %d, Y: %d, boost: %d, ошибка: %s",
                            x, y, defend_boost, tostring(def_err)))
                    error(tx_error)
                end
            end
        end

        if user_id then
            local ok, err = sqlite:execute(
                string.format("UPDATE users SET %s = %s + 1 WHERE id = ?;", count_col, count_col), user_id)

            if ok ~= sqlite.DONE then
                tx_error = "Ошибка обновления счётчика зданий"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка обновления счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                        user_id, count_col, tostring(err) or tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local limit_info = limit_config[build_type]
            if limit_info then
                for limit_key, values in pairs(limit_info) do
                    local delta = values[build_level]
                    if delta then
                        local current, get_err = get_key(user_id, limit_key)
                        if not current then
                            tx_error = "Ошибка получения текущего лимита " .. limit_key
                            logs:write("error",
                                string.format("[services/grid/build/create.lua] Ошибка получения текущего лимита. user_id: %d, limit_key: %s, ошибка: %s",
                                    user_id, limit_key, tostring(get_err)))
                            error(tx_error)
                        end

                        local new_value = current + delta
                        local ok_set, set_err = set_key(user_id, limit_key .. " = ?", new_value)
                        if not ok_set then
                            tx_error = "Ошибка установки лимита " .. limit_key
                            logs:write("error",
                                string.format("[services/grid/build/create.lua] Ошибка установки лимита. user_id: %d, limit_key: %s, new_value: %d, ошибка: %s",
                                    user_id, limit_key, new_value, tostring(set_err)))
                            error(tx_error)
                        end
                    end
                end
            end
        end
    end

    local ok, err = transaction("services/grid/build/create.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/create.lua] Ошибка создания здания. Ошибка: %s, X: %d, Y: %d, build_type: %d, build_level: %d",
                message, x, y, build_type, build_level))

        return nil, "Ошибка создания здания"
    end

    logs:write("info",
        string.format("[services/grid/build/create.lua] Создано здание. X: %d, Y: %d, build_type: %d, build_level: %d",
            x, y, build_type, build_level))

    return true
end

return create