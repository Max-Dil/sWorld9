-- game/services/bots/good/create_unit.lua
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local cell_check = require("services.grid.cell.check")
local unit_fields = require("services.grid.unit.fields.constants")
local unit_limit = require("states.unit.limit")
local transaction = require("services.transaction")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local create_unit = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y
    local army_type = action.army_type
    local count = action.count

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    if type(army_type) ~= "number" or unit_fields.columns[army_type] == nil then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, army_type: %s, причина: unit.army_type_unknown",
                user_id, tostring(army_type)))
        return false, "unit.army_type_unknown"
    end

    if type(count) ~= "number" or count % 1 ~= 0 or count < good_constants.min_amount or count > good_constants.max_amount then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, count: %s, причина: bot.amount_invalid",
                user_id, tostring(count)))
        return false, "bot.amount_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/create_unit.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local exists, check_err = cell_check(x, y)

    if exists == nil then
        logs:write("error",
            string.format("[services/bots/good/create_unit.lua] Ошибка проверки существования клетки. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(check_err)))
        return false, check_err or "common.execute_failed"
    end

    if not exists then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, x: %d, y: %d, причина: grid.cell_not_found",
                user_id, x, y))
        return false, "grid.cell_not_found"
    end

    local row, row_err = grid_get_key(x, y, "army_id, army_type, army_count", true)

    if not row then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Не удалось прочитать армию клетки. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(row_err)))
        return false, row_err or "grid.cell_not_found"
    end

    local prev_id = row[1]
    local prev_type = row[2]
    local prev_count = row[3]

    local final_count = count
    local is_merge = false

    if type(prev_id) == "number" and type(prev_type) == "number" and type(prev_count) == "number" then
        if prev_id ~= user_id or prev_type ~= army_type then
            logs:write("warning",
                string.format("[services/bots/good/create_unit.lua] Инструмент create_unit отклонён. user_id: %d, x: %d, y: %d, причина: unit.army_exists",
                    user_id, x, y))
            return false, "unit.army_exists"
        end

        is_merge = true
        final_count = prev_count + count
    end

    local need_space = count * (unit_limit[army_type] or 0)
    local tx_error

    local ok, tx_err = transaction("services/bots/good/create_unit.lua", function ()
        local set_ok, set_err = grid_set_key(x, y,
            "army_id = ?, army_type = ?, army_count = ?, unit_timer = NULL",
            { user_id, army_type, final_count })

        if not set_ok then
            tx_error = set_err or "unit.create_failed"
            logs:write("error",
                string.format("[services/bots/good/create_unit.lua] Не удалось создать армию боту. user_id: %d, x: %d, y: %d, ошибка: %s",
                    user_id, x, y, tostring(set_err)))
            error(tx_error)
        end

        if not is_merge then
            local squads_ok, squads_err = user_set_key(user_id, "count_squads = count_squads + ?", 1)

            if not squads_ok then
                tx_error = squads_err or "user.update_failed"
                logs:write("error",
                    string.format("[services/bots/good/create_unit.lua] Не удалось увеличить счётчик отрядов бота. user_id: %d, ошибка: %s",
                        user_id, tostring(squads_err)))
                error(tx_error)
            end
        end

        local count_ok, count_err = user_set_key(user_id, unit_fields.add[army_type], count)

        if not count_ok then
            tx_error = count_err or "user.update_failed"
            logs:write("error",
                string.format("[services/bots/good/create_unit.lua] Не удалось обновить счётчик юнитов бота. user_id: %d, army_type: %d, ошибка: %s",
                    user_id, army_type, tostring(count_err)))
            error(tx_error)
        end

        if need_space > 0 then
            local mil_ok, mil_err = user_set_key(user_id, "military = military + ?", need_space)

            if not mil_ok then
                tx_error = mil_err or "user.update_failed"
                logs:write("error",
                    string.format("[services/bots/good/create_unit.lua] Не удалось обновить военное место бота. user_id: %d, need_space: %d, ошибка: %s",
                        user_id, need_space, tostring(mil_err)))
                error(tx_error)
            end
        end
    end)

    if not ok then
        return false, tx_error or tostring(tx_err) or "unit.create_failed"
    end

    local logged, log_err = good_log_action(bot_id, "create_unit", {
        x = x,
        y = y,
        army_type = army_type,
        count = count,
        prev_id = prev_id,
        prev_type = prev_type,
        prev_count = prev_count,
        is_merge = is_merge
    })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/create_unit.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/create_unit.lua] Создана армия боту. user_id: %d, bot_id: %d, x: %d, y: %d, army_type: %d, count: %d",
            user_id, bot_id, x, y, army_type, count))

    return true
end

return create_unit