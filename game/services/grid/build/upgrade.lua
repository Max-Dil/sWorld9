-- game/services/grid/build/upgrade.lua
local logs = require("luhtp.logs")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local transaction = require("services.transaction")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local grid_set_key = require("services.grid.set_key")
local limit_config = require("states.build.limit")
local build_price = require("services.grid.build.price")

local upgrade = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local is_build_exists = build_check(x, y)

    if not is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Пытались улучшить несуществующее здание. X: %d, Y: %d",
                x, y))
        return nil, "build.not_found"
    end

    local current_data, current_err = build_get(x, y)

    if not current_data then
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Ошибка получения данных здания. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(current_err)))
        return nil, "build.not_found"
    end

    local next_level = current_data.build_level + 1
    local price, price_err = build_price(current_data.user_id, current_data.build_type, next_level)

    if not price then
        if price_err == "build.price_type_missing" or price_err == "build.price_level_missing" then
            logs:write("warning",
                string.format("[services/grid/build/upgrade.lua] Достигнут максимальный уровень здания. X: %d, Y: %d, build_type: %d, build_level: %d",
                    x, y, current_data.build_type, current_data.build_level))
            return nil, "build.max_level"
        end
        logs:write("warning",
            string.format("[services/grid/build/upgrade.lua] Не удалось получить цену улучшения. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                x, y, current_data.build_type, current_data.build_level, tostring(price_err)))
        return nil, price_err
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
        local build_type = build_data.build_type
        local build_level = build_data.build_level
        local new_level = build_level + 1

        local price, price_err = build_price(user_id, build_type, new_level)

        if not price then
            tx_error = "Достигнут максимальный уровень здания"
            logs:write("warning",
                string.format("[services/grid/build/upgrade.lua] Не удалось получить цену улучшения. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(price_err)))
            error(tx_error)
        end

        local limit_info = limit_config[build_type]

        local ok, err = grid_set_key(x, y, "build_level = ?", new_level)

        if not ok then
            tx_error = "build.upgrade_failed"
            logs:write("error",
                string.format("[services/grid/build/upgrade.lua] Ошибка улучшения здания. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(err)))
            error(tx_error)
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

        return nil, "build.upgrade_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/upgrade.lua] Улучшено здание. X: %d, Y: %d",
            x, y))

    return true
end

return upgrade