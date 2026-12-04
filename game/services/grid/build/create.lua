-- game/services/grid/build/create.lua
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local build_check = require("services.grid.build.check")
local build_fields = require("services.grid.build.fields.constants")
local transaction = require("services.transaction")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")
local build_limits_add = require("services.grid.build.limits.add")
local build_type_id = require("states.build.type_id")
local clans_progress_add = require("services.clans.progress.add")
local quest_progress_add = require("services.quests.progress.add")
local quest_defs = require("states.quests.defs")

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

    local count_col = build_fields.columns[build_type]

    if not count_col then
        logs:write("warning",
            string.format("[services/grid/build/create.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "build.type_unknown"
    end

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
                tx_error = get_err or "common.execute_failed"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка получения счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                        user_id, count_col, tostring(get_err)))
                error(tx_error)
            end

            local ok_count, count_err = set_key(user_id, build_fields.set[build_type], current + 1)

            if not ok_count then
                tx_error = count_err or "user.update_failed"
                logs:write("error",
                    string.format("[services/grid/build/create.lua] Ошибка обновления счётчика зданий. user_id: %d, колонка: %s, ошибка: %s",
                        user_id, count_col, tostring(count_err)))
                error(tx_error)
            end

            local ok_limits, limits_err = build_limits_add("services/grid/build/create.lua", user_id, build_type, build_level)

            if not ok_limits then
                tx_error = limits_err
                error(tx_error)
            end

            clans_progress_add(user_id, "build", 1)

            quest_progress_add(user_id, "build_any", 1)

            local quest_key = quest_defs.build_quest_by_type[build_type]

            if quest_key then
                quest_progress_add(user_id, quest_key, 1)
            end

            if build_type == build_type_id.barracks
                or build_type == build_type_id.tank
                or build_type == build_type_id.gunner then
                clans_progress_add(user_id, "military_build", 1)
            end
        end
    end

    local ok, err = transaction("services/grid/build/create.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/create.lua] Ошибка создания здания. Ошибка: %s, X: %d, Y: %d, build_type: %d, build_level: %d",
                message, x, y, build_type, build_level))

        return nil, tx_error or "build.create_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/create.lua] Создано здание. X: %d, Y: %d, build_type: %d, build_level: %d",
            x, y, build_type, build_level))

    return true
end

return create