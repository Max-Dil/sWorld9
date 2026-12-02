-- game/services/bots/good/create_building.lua
local logs = require("luhtp.logs")
local build_create = require("services.grid.build.create")
local build_type_id = require("states.build.type_id")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local create_building = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Инструмент create_building отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y
    local build_type = action.build_type
    local level = action.level

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Инструмент create_building отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    if type(build_type) ~= "number" or build_type % 1 ~= 0 or build_type < 0 or build_type > build_type_id.gunner then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Инструмент create_building отклонён. user_id: %d, build_type: %s, причина: build.type_unknown",
                user_id, tostring(build_type)))
        return false, "build.type_unknown"
    end

    if type(level) ~= "number" or level % 1 ~= 0 or level < good_constants.min_build_level or level > good_constants.max_build_level then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Инструмент create_building отклонён. user_id: %d, level: %s, причина: build.level_invalid",
                user_id, tostring(level)))
        return false, "build.level_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/create_building.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local created, create_err = build_create(x, y, build_type, level)

    if not created then
        logs:write("error",
            string.format("[services/bots/good/create_building.lua] Не удалось создать здание боту. user_id: %d, x: %d, y: %d, build_type: %d, уровень: %d, ошибка: %s",
                user_id, x, y, build_type, level, tostring(create_err)))
        return false, create_err or "build.create_failed"
    end

    local logged, log_err = good_log_action(bot_id, "create_building", {
        x = x,
        y = y,
        build_type = build_type,
        level = level
    })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/create_building.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/create_building.lua] Создано здание боту. user_id: %d, bot_id: %d, x: %d, y: %d, build_type: %d, level: %d",
            user_id, bot_id, x, y, build_type, level))

    return true
end

return create_building