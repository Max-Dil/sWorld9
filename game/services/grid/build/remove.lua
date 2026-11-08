-- game/services/grid/build/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local build_id_type = require("states.build.id_type")
local transaction = require("services.transaction")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local limit_config = require("states.build.limit")
local defend_config = require("states.build.defend")
local defend_decrease = require("services.grid.defend.decrease")

local remove = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local is_build_exists = build_check(x, y)

    if not is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Пытались удалить несуществующее здание. X: %d, Y: %d",
                x, y))
        return nil, "Здание не найдено"
    end

    local tx_error
    local tx_callback = function ()
        local build_data, get_err = build_get(x, y)
        if not build_data then
            tx_error = "Ошибка получения данных здания"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка получения данных здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(get_err)))
            error(tx_error)
        end

        local user_id     = build_data.user_id
        local build_type  = build_data.build_type
        local build_level = build_data.build_level

        local defend_values = defend_config[build_type]
        if defend_values then
            local defend_boost = defend_values[build_level]
            if defend_boost then
                local ok_def, def_err = defend_decrease(x, y, defend_boost)
                if not ok_def then
                    tx_error = "Ошибка понижения защиты клетки"
                    logs:write("error",
                        string.format("[services/grid/build/remove.lua] Ошибка понижения защиты клетки. X: %d, Y: %d, boost: %d, ошибка: %s",
                            x, y, defend_boost, tostring(def_err)))
                    error(tx_error)
                end
            end
        end

        local stmt, err = sqlite:prepare([[
            UPDATE cells
            SET build_type = NULL, build_level = NULL
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "Ошибка подготовки запроса бд"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка подготовки запроса удаления здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "Ошибка удаления здания"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка удаления здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        if user_id and build_type then
            local build_name = build_id_type[build_type]

            if build_name then
                local count_col = "count_build_" .. build_name

                local ok, err = sqlite:execute(
                    string.format("UPDATE users SET %s = %s - 1 WHERE id = ? AND %s > 0;",
                        count_col, count_col, count_col),
                    user_id)

                if ok ~= sqlite.DONE then
                    tx_error = "Ошибка обновления счётчика зданий"
                    logs:write("error",
                        string.format("[services/grid/build/remove.lua] Ошибка обновления счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                            user_id, count_col, tostring(err) or tostring(sqlite:errmsg())))
                    error(tx_error)
                end
            end

            if build_level then
                local limit_info = limit_config[build_type]
                if limit_info then
                    for limit_key, values in pairs(limit_info) do
                        local delta = values[build_level]
                        if delta then
                            local current, get_err = get_key(user_id, limit_key)
                            if not current then
                                tx_error = "Ошибка получения текущего лимита " .. limit_key
                                logs:write("error",
                                    string.format("[services/grid/build/remove.lua] Ошибка получения текущего лимита. user_id: %d, limit_key: %s, ошибка: %s",
                                        user_id, limit_key, tostring(get_err)))
                                error(tx_error)
                            end

                            local new_value = current - delta
                            if new_value < 0 then new_value = 0 end

                            local ok_set, set_err = set_key(user_id, limit_key .. " = ?", new_value)
                            if not ok_set then
                                tx_error = "Ошибка установки лимита " .. limit_key
                                logs:write("error",
                                    string.format("[services/grid/build/remove.lua] Ошибка установки лимита. user_id: %d, limit_key: %s, new_value: %d, ошибка: %s",
                                        user_id, limit_key, new_value, tostring(set_err)))
                                error(tx_error)
                            end
                        end
                    end
                end
            end
        end
    end

    local ok, err = transaction("services/grid/build/remove.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/remove.lua] Ошибка удаления здания. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, "Ошибка удаления здания"
    end

    logs:write("info",
        string.format("[services/grid/build/remove.lua] Удалено здание. X: %d, Y: %d",
            x, y))

    return true
end

return remove