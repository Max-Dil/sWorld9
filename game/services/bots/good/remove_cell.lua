-- game/services/bots/good/remove_cell.lua
local logs = require("luhtp.logs")
local grid_get_key = require("services.grid.get_key")
local cell_remove = require("services.grid.cell.remove")
local build_type_id = require("states.build.type_id")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local remove_cell = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/remove_cell.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/remove_cell.lua] Инструмент remove_cell отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/remove_cell.lua] Инструмент remove_cell отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/remove_cell.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local build_type = grid_get_key(x, y, "build_type")

    if build_type == build_type_id.capital then
        logs:write("warning",
            string.format("[services/bots/good/remove_cell.lua] Инструмент remove_cell отклонён. user_id: %d, x: %d, y: %d, причина: build.capital_protected",
                user_id, x, y))
        return false, "build.capital_protected"
    end

    local removed, remove_err = cell_remove(x, y, user_id)

    if not removed then
        logs:write("error",
            string.format("[services/bots/good/remove_cell.lua] Не удалось удалить клетку бота. x: %d, y: %d, ошибка: %s",
                x, y, tostring(remove_err)))
        return false, remove_err or "grid.cell_remove_failed"
    end

    local logged, log_err = good_log_action(bot_id, "remove_cell", { x = x, y = y })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/remove_cell.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/remove_cell.lua] Удалена клетка бота. user_id: %d, bot_id: %d, x: %d, y: %d",
            user_id, bot_id, x, y))

    return true
end

return remove_cell