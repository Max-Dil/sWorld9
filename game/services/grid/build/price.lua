-- game/services/grid/build/price.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_price = require("states.build.price")
local build_growth = require("states.build.growth")
local build_id_type = require("states.build.id_type")

local get_price = function (user_id, build_type, build_level)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] user_id должен быть положительным целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id должен быть положительным целым числом"
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 or build_type <= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] build_type должен быть положительным целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build_type должен быть положительным целым числом"
    end
    if type(build_level) ~= "number" or build_level % 1 ~= 0 or build_level <= 0 then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] build_level должен быть положительным целым числом. build_level: %s, Тип: %s",
                tostring(build_level), type(build_level)))
        return nil, "build_level должен быть положительным целым числом"
    end

    local build_name = build_id_type[build_type]
    if not build_name then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "Неизвестный тип здания"
    end

    local base_price = build_price[build_type]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Нет цен для типа здания. build_type: %d",
                build_type))
        return nil, "Нет цен для данного типа здания"
    end

    local level_price = base_price[build_level]
    if not level_price then
        logs:write("warning",
            string.format("[services/grid/build/price.lua] Нет цен для уровня здания. build_type: %d, build_level: %d",
                build_type, build_level))
        return nil, "Нет цен для данного уровня здания"
    end

    local growth_percent = build_growth[build_type] or 0
    local count_col = "count_build_" .. build_name

    local stmt, err = sqlite:prepare(string.format("SELECT %s FROM users WHERE id = ?;", count_col))
    if not stmt then
        logs:write("error",
            string.format("[services/grid/build/price.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()
    local count = 0
    if res == sqlite.ROW then
        count = stmt:get_value(0)
    end

    local multiplier = 1 + (count * growth_percent / 100)

    local result = {}
    for resource_id, price in pairs(level_price) do
        result[resource_id] = math.ceil(price * multiplier)
    end

    return result, multiplier
end

return get_price