-- game/services/grid/build/price.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_price = require("states.build.price")
local build_growth = require("states.build.growth")
local build_id_type = require("states.build.id_type")
local user_get_key = require("services.user.get_key")

local get_price = function (user_id, build_type, build_level)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] build_type должен быть целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build.type_invalid"
    end
    if type(build_level) ~= "number" or build_level % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] build_level должен быть целым числом. build_level: %s, Тип: %s",
                tostring(build_level), type(build_level)))
        return nil, "build.level_invalid"
    end

    local build_name = build_id_type[build_type]
    if not build_name then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "build.type_unknown"
    end

    local base_price = build_price[build_type]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Нет цен для типа здания. build_type: %d",
                build_type))
        return nil, "build.price_type_missing"
    end

    local level_price = base_price[build_level]
    if not level_price then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Нет цен для уровня здания. build_type: %d, build_level: %d",
                build_type, build_level))
        return nil, "build.price_level_missing"
    end

    local growth_percent = build_growth[build_type] or 0
    local count_col = "count_build_" .. build_name

    local count, err = user_get_key(user_id, count_col)

    if not count then
        logs:write("error", string.format(
            "[services/grid/build/price.lua] Данные о количестве зданий игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local multiplier = 1 + (count * growth_percent / 100)

    local result = {}
    for resource_id, price in pairs(level_price) do
        result[resource_id] = math.ceil(price * multiplier)
    end

    return result, multiplier
end

return get_price