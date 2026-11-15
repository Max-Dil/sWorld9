-- game/services/grid/build/buy.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local build_price = require("states.build.price")
local build_growth = require("states.build.growth")
local build_id_type = require("states.build.id_type")
local resource_type_id = require("states.resource.type_id")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")

local buy = function (user_id, build_type, build_level)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] build_type должен быть целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build.type_invalid"
    end
    if type(build_level) ~= "number" or build_level % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] build_level должен быть целым числом. build_level: %s, Тип: %s",
                tostring(build_level), type(build_level)))
        return nil, "build.level_invalid"
    end

    local build_name = build_id_type[build_type]
    if not build_name then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Неизвестный тип здания. build_type: %d",
                build_type))
        return nil, "build.type_unknown"
    end

    local price_by_level = build_price[build_type]
    if not price_by_level then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Нет цен для типа здания. build_type: %d",
                build_type))
        return nil, "build.price_type_missing"
    end

    local base_price = price_by_level[build_level]
    if not base_price then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Нет цен для уровня здания. build_type: %d, build_level: %d",
                build_type, build_level))
        return nil, "build.price_level_missing"
    end

    local row, err = user_get_key(user_id, "count_build_" .. build_name .. ", wood, stone, iron, gold, money, energy", true)

    if not row then
       logs:write("warning",
            string.format("[services/grid/build/buy.lua] Ошибка получения даннфх игрока. user_id: %d, err: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local count = row[1]
    local have_wood = row[2]
    local have_stone = row[3]
    local have_iron = row[4]
    local have_gold = row[5]
    local have_money = row[6]
    local have_energy = row[7]

    local growth = build_growth[build_type] or 0
    local multiplier = 1 + count * growth / 100

    local need_wood = math.ceil((base_price[resource_type_id.wood] or 0) * multiplier)
    local need_stone = math.ceil((base_price[resource_type_id.stone] or 0) * multiplier)
    local need_iron = math.ceil((base_price[resource_type_id.iron] or 0) * multiplier)
    local need_gold = math.ceil((base_price[resource_type_id.gold] or 0) * multiplier)
    local need_money = math.ceil((base_price[resource_type_id.money] or 0) * multiplier)

    if have_wood < need_wood or have_stone < need_stone or have_iron < need_iron or have_gold < need_gold or have_money < need_money then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Недостаточно ресурсов. user_id: %d, build_type: %d, build_level: %d, wood: %d/%d, stone: %d/%d, iron: %d/%d, gold: %d/%d, money: %d/%d",
                user_id, build_type, build_level, have_wood, need_wood, have_stone, need_stone, have_iron, need_iron, have_gold, need_gold, have_money, need_money))
        return nil, "common.not_enough_resources"
    end

    if type(have_energy) ~= "number" then
        logs:write("error",
            string.format("[services/grid/build/buy.lua] Некорректное значение энергии. user_id: %d, energy: %s",
                user_id, tostring(have_energy)))
        return nil, "common.execute_failed"
    end

    if have_energy < 1 then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Недостаточно энергии. user_id: %d, build_type: %d, build_level: %d, energy: %d/1",
                user_id, build_type, build_level, have_energy))
        return nil, "common.not_enough_energy"
    end

    local upd_success, upd_err = user_set_key(user_id, [[
        wood  = wood  - ?,
        stone = stone - ?,
        iron  = iron  - ?,
        gold  = gold  - ?,
        money = money - ?,
        energy = energy - ?
    ]], {need_wood, need_stone, need_iron, need_gold, need_money, 1})

    if not upd_success then
        logs:write("error",
            string.format("[services/grid/build/buy.lua] Ошибка списания ресурсов. user_id: %d, ошибка: %s",
                user_id, tostring(upd_err)))
        return nil, "common.deduct_failed"
    end

    logs:write("info",
        string.format("[services/grid/build/buy.lua] Ресурсы и энергия списаны. user_id: %d, build_type: %d, build_level: %d",
            user_id, build_type, build_level))

    return true
end

return buy