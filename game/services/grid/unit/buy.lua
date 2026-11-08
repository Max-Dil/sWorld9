-- game/services/grid/unit/buy.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local unit_price = require("states.unit.price")
local unit_growth = require("states.unit.growth")
local unit_id_type = require("states.unit.id_type")
local resource_type_id = require("states.resource.type_id")

local buy = function (user_id, army_type, army_count)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] user_id должен быть положительным целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id должен быть положительным целым числом"
    end
    if type(army_type) ~= "number" or army_type % 1 ~= 0 or army_type < 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] army_type должен быть неотрицательным целым числом. army_type: %s, Тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "army_type должен быть неотрицательным целым числом"
    end
    if type(army_count) ~= "number" or army_count % 1 ~= 0 or army_count <= 0 then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] army_count должен быть положительным целым числом. army_count: %s, Тип: %s",
                tostring(army_count), type(army_count)))
        return nil, "army_count должен быть положительным целым числом"
    end

    local unit_name = unit_id_type[army_type]
    if not unit_name then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Неизвестный тип юнита. army_type: %d",
                army_type))
        return nil, "Неизвестный тип юнита"
    end

    local base_price = unit_price[army_type]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Нет цен для типа юнита. army_type: %d",
                army_type))
        return nil, "Нет цен для данного типа юнита"
    end

    local stmt, err = sqlite:prepare(
        "SELECT count_" .. unit_name .. ", wood, stone, iron, gold, money FROM users WHERE id = ?;")

    if not stmt then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Ошибка подготовки запроса к бд. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "Данные игрока не найдены"
    end

    local row = stmt:get_values()
    local current_count = row[1]
    local have_wood = row[2]
    local have_stone = row[3]
    local have_iron = row[4]
    local have_gold = row[5]
    local have_money = row[6]

    local growth = unit_growth[army_type] or 0
    local multiplier_total = army_count
    if growth > 0 then
        local sum_i = army_count * current_count + army_count * (army_count - 1) / 2
        multiplier_total = army_count + sum_i * growth / 100
    end

    local need_wood  = math.ceil((base_price[resource_type_id.wood]  or 0) * multiplier_total)
    local need_stone = math.ceil((base_price[resource_type_id.stone] or 0) * multiplier_total)
    local need_iron  = math.ceil((base_price[resource_type_id.iron]  or 0) * multiplier_total)
    local need_gold  = math.ceil((base_price[resource_type_id.gold]  or 0) * multiplier_total)
    local need_money = math.ceil((base_price[resource_type_id.money] or 0) * multiplier_total)

    if have_wood < need_wood or have_stone < need_stone or have_iron < need_iron
        or have_gold < need_gold or have_money < need_money then
        logs:write("warning",
            string.format("[services/grid/unit/buy.lua] Недостаточно ресурсов. user_id: %d, army_type: %d, army_count: %d, wood: %d/%d, stone: %d/%d, iron: %d/%d, gold: %d/%d, money: %d/%d",
                user_id, army_type, army_count,
                have_wood, need_wood, have_stone, need_stone, have_iron, need_iron,
                have_gold, need_gold, have_money, need_money))
        return nil, "Недостаточно ресурсов"
    end

    local upd, upd_err = sqlite:prepare([[
        UPDATE users SET
            wood  = wood  - ?,
            stone = stone - ?,
            iron  = iron  - ?,
            gold  = gold  - ?,
            money = money - ?
        WHERE id = ?;
    ]])

    if not upd then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Ошибка подготовки запроса на списание. user_id: %d, ошибка: %s",
                user_id, tostring(upd_err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    upd:bind_values(need_wood, need_stone, need_iron, need_gold, need_money, user_id)

    local upd_res = upd:step()

    if upd_res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/unit/buy.lua] Ошибка списания ресурсов. user_id: %d, ошибка: %s",
                user_id, tostring(sqlite:errmsg())))
        return nil, "Ошибка списания ресурсов"
    end

    logs:write("info",
        string.format("[services/grid/unit/buy.lua] Ресурсы списаны. user_id: %d, army_type: %d, army_count: %d",
            user_id, army_type, army_count))

    return true
end

return buy