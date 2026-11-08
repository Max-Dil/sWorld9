-- game/services/grid/build/upgrade.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local transaction = require("services.transaction")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local limit_config  = require("states.build.limit")
local price_config  require("states.build.price")
local defend_config = require("states.build.defend")

local upgrade = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end

    local is_build_exists = build_check(x, y)

    if not is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Пытались улучшить несуществующее здание. X: %d, Y: %d",
                x, y))
        return nil, "Здание не найдено"
    end

    local tx_error
    local tx_callback = function ()
        local build_data, get_err = build_get(x, y)
        if not build_data then
            tx_error = "Ошибка получения данных здания"
            logs:write("error",
                string.format("[services/grid/build/upgrade.lua] Ошибка получения данных здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(get_err)))
            error(tx_error)
        end

        local user_id = build_data.user_id
        local build_type  = build_data.build_type
        local build_level = build_data.build_level
        local new_level = build_level + 1

        local price_table = price_config[build_type]
        if not price_table or not price_table[new_level] then
            tx_error = "Достигнут максимальный уровень здания"
            logs:write("warning",
                string.format("[services/grid/build/upgrade.lua] Достигнут максимальный уровень. X: %d, Y: %d, build_type: %d, build_level: %d",
                    x, y, build_type, build_level))
            error(tx_error)
        end

        local limit_info = limit_config[build_type]

        local stmt, err = sqlite:prepare([[
            UPDATE cells
            SET build_level = ?
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "Ошибка подготовки запроса бд"
            logs:write("error",
                string.format("[services/grid/build/upgrade.lua] Ошибка подготовки запроса улучшения здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(new_level, x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "Ошибка улучшения здания"
            logs:write("error",
                string.format("[services/grid/build/upgrade.lua] Ошибка улучшения здания. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local defend_values = defend_config[build_type]
        if defend_values then
            local old_defend = defend_values[build_level]
            local new_defend = defend_values[new_level]
            if old_defend and new_defend then
                local delta = new_defend - old_defend
                if delta ~= 0 then
                    local current_defender, get_def_err = grid_get_key(x, y, "defender")
                    if current_defender == nil then
                        tx_error = "Ошибка получения текущей защиты клетки"
                        logs:write("error",
                            string.format("[services/grid/build/upgrade.lua] Ошибка получения текущей защиты клетки. X: %d, Y: %d, ошибка: %s",
                                x, y, tostring(get_def_err)))
                        error(tx_error)
                    end

                    local new_defender = current_defender + delta
                    if new_defender < 0 then new_defender = 0 end

                    local ok_def, def_err = grid_set_key(x, y, "defender = ?", new_defender)
                    if not ok_def then
                        tx_error = "Ошибка установки защиты клетки"
                        logs:write("error",
                            string.format("[services/grid/build/upgrade.lua] Ошибка установки защиты клетки. X: %d, Y: %d, new_defender: %d, ошибка: %s",
                                x, y, new_defender, tostring(def_err)))
                        error(tx_error)
                    end
                end
            end
        end

        if limit_info then
            for limit_key, values in pairs(limit_info) do
                local old_val = values[build_level]
                local new_val = values[new_level]
                if old_val and new_val then
                    local delta = new_val - old_val
                    if delta ~= 0 then
                        local current, get_err = get_key(user_id, limit_key)
                        if not current then
                            tx_error = "Ошибка получения текущего лимита " .. limit_key
                            logs:write("error",
                                string.format("[services/grid/build/upgrade.lua] Ошибка получения текущего лимита. user_id: %d, limit_key: %s, ошибка: %s",
                                    user_id, limit_key, tostring(get_err)))
                            error(tx_error)
                        end

                        local new_limit = current + delta
                        local ok_set, set_err = set_key(user_id, limit_key .. " = ?", new_limit)
                        if not ok_set then
                            tx_error = "Ошибка установки лимита " .. limit_key
                            logs:write("error",
                                string.format("[services/grid/build/upgrade.lua] Ошибка установки лимита. user_id: %d, limit_key: %s, new_limit: %d, ошибка: %s",
                                    user_id, limit_key, new_limit, tostring(set_err)))
                            error(tx_error)
                        end
                    end
                end
            end
        end
    end

    local ok, err = transaction("services/grid/build/upgrade.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/upgrade.lua] Ошибка улучшения здания. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, "Ошибка улучшения здания"
    end

    logs:write("info",
        string.format("[services/grid/build/upgrade.lua] Улучшено здание. X: %d, Y: %d",
            x, y))

    return true
end

return upgrade