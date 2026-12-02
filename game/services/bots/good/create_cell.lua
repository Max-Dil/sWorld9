-- game/services/bots/good/create_cell.lua
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local cell_create = require("services.grid.cell.create")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local create_cell = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/create_cell.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/create_cell.lua] Инструмент create_cell отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/create_cell.lua] Инструмент create_cell отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/create_cell.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local exists, check_err = cell_check(x, y)

    if exists == nil then
        logs:write("error",
            string.format("[services/bots/good/create_cell.lua] Ошибка проверки существования клетки. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(check_err)))
        return false, check_err or "common.execute_failed"
    end

    if exists then
        logs:write("warning",
            string.format("[services/bots/good/create_cell.lua] Инструмент create_cell отклонён. user_id: %d, x: %d, y: %d, причина: grid.cell_exists",
                user_id, x, y))
        return false, "grid.cell_exists"
    end

    local created, create_err = cell_create(x, y, user_id, 0, 0, 0, 0, nil)

    if not created then
        logs:write("error",
            string.format("[services/bots/good/create_cell.lua] Не удалось создать клетку боту. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(create_err)))
        return false, create_err or "grid.cell_create_failed"
    end

    local logged, log_err = good_log_action(bot_id, "create_cell", { x = x, y = y })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/create_cell.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/create_cell.lua] Создана клетка боту. user_id: %d, bot_id: %d, x: %d, y: %d",
            user_id, bot_id, x, y))

    return true
end

return create_cell