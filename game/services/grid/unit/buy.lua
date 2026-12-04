-- game/services/grid/unit/buy.lua
local logs = require("luhtp.logs")
local unit_limit = require("states.unit.limit")
local unit_price = require("services.grid.unit.price")
local resource_type_id = require("states.resource.type_id")
local user_get_key = require("services.user.get_key")
local user_pay = require("services.user.pay")
local clans_progress_add = require("services.clans.progress.add")
local quest_progress_add = require("services.quests.progress.add")

local buy = function (user_id, army_type, army_count)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(army_type) ~= "number" or army_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] army_type должен быть целым числом. army_type: %s, Тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "unit.army_type_invalid"
    end
    if type(army_count) ~= "number" or army_count % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] army_count должен быть целым числом. army_count: %s, Тип: %s",
                tostring(army_count), type(army_count)))
        return nil, "unit.count_invalid"
    end

    local price, price_err = unit_price(user_id, army_type, army_count)

    if not price then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Не удалось получить цену юнитов. user_id: %d, army_type: %d, army_count: %d, ошибка: %s",
                user_id, army_type, army_count, tostring(price_err)))
        return nil, price_err
    end

    local row, err = user_get_key(user_id, "military, limit_military", true)

    if not row then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Данные игрока не найдены. user_id: %d, error: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local military = row[1]
    local limit_military = row[2]

    if type(military) ~= "number" or type(limit_military) ~= "number" then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Некорректные данные военного лимита. user_id: %d, military: %s, limit_military: %s",
                user_id, tostring(military), tostring(limit_military)))
        return nil, "common.player_not_found"
    end

    local unit_space = unit_limit[army_type]
    if type(unit_space) ~= "number" or unit_space <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Не задано военное место для типа юнита. user_id: %d, army_type: %d",
                user_id, army_type))
        return nil, "unit.type_unknown"
    end

    local need_space = army_count * unit_space

    if military + need_space > limit_military then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Недостаточно военного места. user_id: %d, army_type: %d, army_count: %d, military: %d, limit_military: %d, need_space: %d",
                user_id, army_type, army_count, military, limit_military, need_space))
        return nil, "unit.limit_reached"
    end

    local paid, pay_err = user_pay(user_id, {
        wood = price[resource_type_id.wood] or 0,
        stone = price[resource_type_id.stone] or 0,
        iron = price[resource_type_id.iron] or 0,
        gold = price[resource_type_id.gold] or 0,
        money = price[resource_type_id.money] or 0,
    }, 1)

    if not paid then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Оплата найма не выполнена. user_id: %d, army_type: %d, army_count: %d, ошибка: %s",
                user_id, army_type, army_count, tostring(pay_err)))
        return nil, pay_err
    end

    clans_progress_add(user_id, "unit_military", army_count * unit_space)

    quest_progress_add(user_id, "recruit_units", army_count)

    logs:write("info",
        string.format("[services/grid/unit/buy.lua] Ресурсы и энергия списаны. user_id: %d, army_type: %d, army_count: %d",
            user_id, army_type, army_count))

    return true
end

return buy