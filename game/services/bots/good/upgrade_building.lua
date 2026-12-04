-- game/services/bots/good/upgrade_building.lua
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")
local build_get = require("services.grid.build.get")
local build_limits_diff = require("services.grid.build.limits.diff")
local build_type_id = require("states.build.type_id")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local upgrade_building = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Инструмент upgrade_building отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Инструмент upgrade_building отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/upgrade_building.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local data, get_err = build_get(x, y)

    if not data then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Инструмент upgrade_building отклонён. user_id: %d, x: %d, y: %d, причина: %s",
                user_id, x, y, tostring(get_err or "build.not_found")))
        return false, "build.not_found"
    end

    local max_level = data.build_type == build_type_id.capital and good_constants.max_build_level or good_constants.max_regular_build_level

    if data.build_level >= max_level then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Инструмент upgrade_building отклонён. user_id: %d, x: %d, y: %d, причина: build.max_level",
                user_id, x, y))
        return false, "build.max_level"
    end

    local new_level = data.build_level + 1
    local ok_set, set_err = grid_set_key(x, y, "build_level = ?", new_level)

    if not ok_set then
        logs:write("error",
            string.format("[services/bots/good/upgrade_building.lua] Не удалось улучшить здание бота. x: %d, y: %d, ошибка: %s",
                x, y, tostring(set_err)))
        return false, set_err or "build.upgrade_failed"
    end

    local ok_limits, limits_err = build_limits_diff("services/bots/good/upgrade_building.lua", data.user_id, data.build_type, data.build_level, new_level)

    if not ok_limits then
        logs:write("error",
            string.format("[services/bots/good/upgrade_building.lua] Не удалось пересчитать лимиты после улучшения. user_id: %s, ошибка: %s",
                tostring(data.user_id), tostring(limits_err)))
        return false, limits_err or "user.update_failed"
    end

    local logged, log_err = good_log_action(bot_id, "upgrade_building", {
        x = x,
        y = y,
        build_type = data.build_type,
        prev_level = data.build_level
    })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/upgrade_building.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/upgrade_building.lua] Улучшено здание бота. user_id: %d, bot_id: %d, x: %d, y: %d, new_level: %d",
            user_id, bot_id, x, y, new_level))

    return true
end

return upgrade_building