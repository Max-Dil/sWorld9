-- game/services/bots/good/create_city.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cell_check = require("services.grid.cell.check")
local city_check = require("services.grid.city.check")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local create_city = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Инструмент create_city отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y
    local name = action.name

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Инструмент create_city отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    if type(name) ~= "string" or #name < good_constants.min_name_length or #name > good_constants.max_name_length or name:match("^[%z\1-\31]") ~= nil then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Инструмент create_city отклонён. user_id: %d, name: %s, причина: bots.city_name_invalid",
                user_id, tostring(name)))
        return false, "bots.city_name_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/create_city.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local exists, check_err = cell_check(x, y)

    if exists == nil then
        logs:write("error",
            string.format("[services/bots/good/create_city.lua] Ошибка проверки существования клетки. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(check_err)))
        return false, check_err or "common.execute_failed"
    end

    if not exists then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Инструмент create_city отклонён. user_id: %d, x: %d, y: %d, причина: grid.cell_not_found",
                user_id, x, y))
        return false, "grid.cell_not_found"
    end

    local city_exists, city_err = city_check(x, y)

    if city_exists == nil then
        logs:write("error",
            string.format("[services/bots/good/create_city.lua] Ошибка проверки существования города. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(city_err)))
        return false, city_err or "common.execute_failed"
    end

    if city_exists then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Инструмент create_city отклонён. user_id: %d, x: %d, y: %d, причина: city.exists",
                user_id, x, y))
        return false, "city.exists"
    end

    local res, err = sqlite:execute(
        "INSERT INTO cities (x, y, city_name) VALUES (?, ?, ?)", x, y, name)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/good/create_city.lua] Не удалось создать город боту. x: %d, y: %d, ошибка: %s",
                x, y, tostring(err or sqlite:errmsg())))
        return false, "city.create_failed"
    end

    local logged, log_err = good_log_action(bot_id, "create_city", { x = x, y = y, name = name })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/create_city.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/create_city.lua] Создан город боту. user_id: %d, bot_id: %d, x: %d, y: %d, name: %s",
            user_id, bot_id, x, y, name))

    return true
end

return create_city