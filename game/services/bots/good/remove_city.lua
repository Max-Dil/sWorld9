-- game/services/bots/good/remove_city.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local city_remove = require("services.grid.city.remove")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local remove_city = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/remove_city.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/remove_city.lua] Инструмент remove_city отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/remove_city.lua] Инструмент remove_city отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/remove_city.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local stmt, err = sqlite:prepare("SELECT city_name FROM cities WHERE x = ? AND y = ?")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/good/remove_city.lua] Не удалось подготовить чтение города. x: %d, y: %d, ошибка: %s",
                x, y, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    if stmt:step() ~= sqlite.ROW then
        logs:write("warning",
            string.format("[services/bots/good/remove_city.lua] Инструмент remove_city отклонён. user_id: %d, x: %d, y: %d, причина: city.not_found",
                user_id, x, y))
        return false, "city.not_found"
    end

    local name = stmt:get_value(0)
    local removed, remove_err = city_remove(x, y)

    if not removed then
        logs:write("error",
            string.format("[services/bots/good/remove_city.lua] Не удалось удалить город бота. x: %d, y: %d, ошибка: %s",
                x, y, tostring(remove_err)))
        return false, remove_err or "city.remove_failed"
    end

    local logged, log_err = good_log_action(bot_id, "remove_city", { x = x, y = y, name = name })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/remove_city.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/remove_city.lua] Удалён город бота. user_id: %d, bot_id: %d, x: %d, y: %d, name: %s",
            user_id, bot_id, x, y, tostring(name)))

    return true
end

return remove_city