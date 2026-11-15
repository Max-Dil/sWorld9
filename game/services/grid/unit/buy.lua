-- game/services/grid/unit/buy.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local unit_price = require("states.unit.price")
local unit_growth = require("states.unit.growth")
local unit_limit = require("states.unit.limit")
local unit_id_type = require("states.unit.id_type")
local resource_type_id = require("states.resource.type_id")
local user_get_key = require("services.user.get_key")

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

    local unit_name = unit_id_type[army_type]
    if not unit_name then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Неизвестный тип юнита. army_type: %d",
                army_type))
        return nil, "unit.type_unknown"
    end

    local base_price = unit_price[army_type]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Нет цен для типа юнита. army_type: %d",
                army_type))
        return nil, "unit.price_type_missing"
    end

    local row, err = user_get_key(user_id, "count_" .. unit_name .. ", wood, stone, iron, gold, money, military, limit_military, energy", true)

    if not row then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Данные игрока не найдены. user_id: %d, error: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local current_count = row[1]
    local have_wood = row[2]
    local have_stone = row[3]
    local have_iron = row[4]
    local have_gold = row[5]
    local have_money = row[6]
    local military = row[7]
    local limit_military = row[8]
    local have_energy = row[9]

    if type(have_energy) ~= "number" then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Некорректное значение энергии. user_id: %d, energy: %s",
                user_id, tostring(have_energy)))
        return nil, "common.execute_failed"
    end

    if have_energy < 1 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Недостаточно энергии. user_id: %d, army_type: %d, army_count: %d, energy: %d/1",
                user_id, army_type, army_count, have_energy))
        return nil, "common.not_enough_energy"
    end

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

    local growth = unit_growth[army_type] or 0
    local multiplier_total = army_count
    if growth > 0 then
        local sum_i = army_count * current_count + army_count * (army_count - 1) / 2
        multiplier_total = army_count + sum_i * growth / 100
    end

    local need_wood = math.ceil((base_price[resource_type_id.wood] or 0) * multiplier_total)
    local need_stone = math.ceil((base_price[resource_type_id.stone] or 0) * multiplier_total)
    local need_iron = math.ceil((base_price[resource_type_id.iron] or 0) * multiplier_total)
    local need_gold = math.ceil((base_price[resource_type_id.gold] or 0) * multiplier_total)
    local need_money = math.ceil((base_price[resource_type_id.money] or 0) * multiplier_total)

    if have_wood < need_wood or have_stone < need_stone or have_iron < need_iron or have_gold < need_gold or have_money < need_money then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Недостаточно ресурсов. user_id: %d, army_type: %d, army_count: %d, wood: %d/%d, stone: %d/%d, iron: %d/%d, gold: %d/%d, money: %d/%d",
                user_id, army_type, army_count, have_wood, need_wood, have_stone, need_stone, have_iron, need_iron, have_gold, need_gold, have_money, need_money))
        return nil, "common.not_enough_resources"
    end

    local upd, upd_err = sqlite:prepare([[
        UPDATE users SET
            wood  = wood  - ?,
            stone = stone - ?,
            iron  = iron  - ?,
            gold  = gold  - ?,
            money = money - ?,
            energy = energy - ?
        WHERE id = ?;
    ]])

    if not upd then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Ошибка подготовки запроса на списание. user_id: %d, ошибка: %s",
                user_id, tostring(upd_err)))
        return nil, "common.prepare_failed"
    end

    upd:bind_values(need_wood, need_stone, need_iron, need_gold, need_money, 1, user_id)

    local upd_res = upd:step()

    if upd_res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Ошибка списания ресурсов. user_id: %d, ошибка: %s",
                user_id, tostring(sqlite:errmsg())))
        return nil, "common.deduct_failed"
    end

    logs:write("info",
        string.format("[services/grid/unit/buy.lua] Ресурсы и энергия списаны. user_id: %d, army_type: %d, army_count: %d",
            user_id, army_type, army_count))

    return true
end

return buy