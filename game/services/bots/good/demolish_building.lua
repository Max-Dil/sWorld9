-- game/services/bots/good/demolish_building.lua
local logs = require("luhtp.logs")
local build_get = require("services.grid.build.get")
local build_remove = require("services.grid.build.remove")
local build_type_id = require("states.build.type_id")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local demolish_building = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Инструмент demolish_building отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Инструмент demolish_building отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/demolish_building.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local data, get_err = build_get(x, y)

    if not data then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Инструмент demolish_building отклонён. user_id: %d, x: %d, y: %d, причина: %s",
                user_id, x, y, tostring(get_err or "build.not_found")))
        return false, "build.not_found"
    end

    if data.build_type == build_type_id.capital then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Инструмент demolish_building отклонён. user_id: %d, x: %d, y: %d, причина: build.capital_protected",
                user_id, x, y))
        return false, "build.capital_protected"
    end

    local removed, remove_err = build_remove(x, y)

    if not removed then
        logs:write("error",
            string.format("[services/bots/good/demolish_building.lua] Не удалось снести здание бота. x: %d, y: %d, ошибка: %s",
                x, y, tostring(remove_err)))
        return false, remove_err or "build.remove_failed"
    end

    local logged, log_err = good_log_action(bot_id, "demolish_building", {
        x = x,
        y = y,
        build_type = data.build_type,
        prev_level = data.build_level
    })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/demolish_building.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/demolish_building.lua] Снесено здание бота. user_id: %d, bot_id: %d, x: %d, y: %d",
            user_id, bot_id, x, y))

    return true
end

return demolish_building