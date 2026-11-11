-- game/services/grid/unit/price.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local unit_price= require("states.unit.price")
local unit_growth = require("states.unit.growth")
local unit_id_type = require("states.unit.id_type")
local user_get_key = require("services.user.get_key")

local get_price = function (user_id, army_type, army_count)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/price.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(army_type) ~= "number" or army_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/price.lua] army_type должен быть целым числом. army_type: %s, Тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "unit.army_type_invalid"
    end
    if type(army_count) ~= "number" or army_count % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/price.lua] army_count должен быть целым числом. army_count: %s, Тип: %s",
                tostring(army_count), type(army_count)))
        return nil, "unit.count_invalid"
    end

    local unit_name = unit_id_type[army_type]
    if not unit_name then
        logs:write("warning",
            string.format("[services/grid/unit/price.lua] Неизвестный тип юнита. army_type: %d",
                army_type))
        return nil, "unit.type_unknown"
    end

    local base_price = unit_price[army_type]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/unit/price.lua] Нет цен для типа юнита. army_type: %d",
                army_type))
        return nil, "unit.price_type_missing"
    end

    local growth = unit_growth[army_type] or 0
    local count_col = "count_" .. unit_name

    local current_count, err = user_get_key(user_id, count_col)

    if not current_count then
        logs:write("error",
            string.format("[services/grid/unit/price.lua] Данные о количестве юнитов не удалось получить. user_id: %d, error: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local multiplier_total = army_count
    if growth > 0 then
        local sum_i = army_count * current_count + army_count * (army_count - 1) / 2
        multiplier_total = army_count + sum_i * growth / 100
    end

    local result = {}
    for resource_id, base in pairs(base_price) do
        result[resource_id] = math.ceil(base * multiplier_total)
    end

    return result, multiplier_total
end

return get_price