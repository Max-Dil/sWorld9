-- game/services/grid/build/create.lua
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local build_check = require("services.grid.build.check")
local build_id_type = require("states.build.id_type")
local transaction = require("services.transaction")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local limit_config = require("states.build.limit")

local create = function (x, y, build_type, build_level)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Тип здания должен быть целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build.type_invalid"
    end
    if type(build_level) ~= "number" or build_level % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Уровень здания должен быть целым числом. build_level: %s, Тип: %s",
                tostring(build_level), type(build_level)))
        return nil, "build.level_invalid"
    end

    local is_cell_exists = cell_check(x, y)

    if not is_cell_exists then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Попытка создать здание на несуществующей клетке. X: %d, Y: %d",
                x, y))
        return nil, "grid.cell_not_found"
    end

    local is_build_exists = build_check(x, y)

    if is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] На этой клетке уже есть здание. X: %d, Y: %d",
                x, y))
        return nil, "build.cell_occupied"
    end

    local build_name = build_id_type[build_type]

    if not build_name then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "build.type_unknown"
    end

    local count_col = "count_build_" .. build_name

    local tx_error
    local tx_callback = function ()
        local user_id, user_err = grid_get_key(x, y, "user_id")

        if not user_id and user_err then
            tx_error = user_err
            logs:write("error",
                string.format("[services/grid/build/create.lua] Ошибка получения user_id клетки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(user_err)))
            error(tx_error)
        end

        local ok_set, set_err = grid_set_key(x, y, "build_type = ?, build_level = ?", { build_type, build_level })

        if not ok_set then
            tx_error = set_err or "build.create_failed"
            logs:write("error",
                string.format("[services/grid/build/create.lua] Ошибка создания здания. X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                    x, y, build_type, build_level, tostring(set_err)))
            error(tx_error)
        end

        if user_id then
            local current, get_err = get_key(user_id, count_col)

            if not current then
                tx_error = get_err or "Ошибка получения счётчика зданий"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка получения счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                        user_id, count_col, tostring(get_err)))
                error(tx_error)
            end

            local ok_count, count_err = set_key(user_id, count_col .. " = ?", current + 1)

            if not ok_count then
                tx_error = count_err or "Ошибка обновления счётчика зданий"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка обновления счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                        user_id, count_col, tostring(count_err)))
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

        return nil, "build.create_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/create.lua] Создано здание. X: %d, Y: %d, build_type: %d, build_level: %d",
            x, y, build_type, build_level))

    return true
end

return create