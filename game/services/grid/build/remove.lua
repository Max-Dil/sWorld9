-- game/services/grid/build/remove.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local build_fields = require("services.grid.build.fields.constants")
local build_limits_diff = require("services.grid.build.limits.diff")
local build_type_id = require("states.build.type_id")
local transaction = require("services.transaction")
local user_set_key = require("services.user.set_key")

local remove = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local is_build_exists = build_check(x, y)

    if not is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/remove.lua] Пытались удалить несуществующее здание. X: %d, Y: %d",
                x, y))
        return nil, "build.not_found"
    end

    local tx_error
    local tx_callback = function ()
        local build_data, get_err = build_get(x, y)
        if not build_data then
            tx_error = "build.not_found"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка получения данных здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(get_err)))
            error(tx_error)
        end

        local user_id = build_data.user_id
        local build_type = build_data.build_type
        local build_level = build_data.build_level

        if build_type == build_type_id.capital then
            tx_error = "build.capital_protected"
            logs:write("warning",
                string.format("[services/grid/build/remove.lua] Мэрию нельзя удалить. X: %d, Y: %d",
                    x, y))
            error(tx_error)
        end

        local stmt, err = sqlite:prepare([[
            UPDATE cells
            SET build_type = NULL, build_level = NULL
            WHERE x = ? AND y = ?;
        ]])

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка подготовки запроса удаления здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(x, y)

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "build.remove_failed"
            logs:write("error",
                string.format("[services/grid/build/remove.lua] Ошибка удаления здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        if user_id and build_type then
            local count_col = build_fields.columns[build_type]

            if count_col then
                local ok, err = user_set_key(user_id, build_fields.sub[build_type])

                if not ok then
                    tx_error = "user.update_failed"
                    logs:write("error",
                        string.format("[services/grid/build/remove.lua] Ошибка обновления счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                            user_id, count_col, tostring(err)))
                    error(tx_error)
                end
            end

            if build_level then
                local ok_limits, limits_err = build_limits_diff("services/grid/build/remove.lua", user_id, build_type, build_level, 0)

                if not ok_limits then
                    tx_error = limits_err
                    error(tx_error)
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

        return nil, tx_error or "build.remove_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/remove.lua] Удалено здание. X: %d, Y: %d",
            x, y))

    return true
end

return remove