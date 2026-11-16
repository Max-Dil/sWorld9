-- game/services/grid/build/buy.lua
local logs = require("luhtp.logs")
local build_price = require("services.grid.build.price")
local resource_type_id = require("states.resource.type_id")
local user_pay = require("services.user.pay")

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

    local price, price_err = build_price(user_id, build_type, build_level)

    if not price then
        logs:write("warning",
            string.format("[services/grid/build/buy.lua] Не удалось получить цену здания. user_id: %d, build_type: %d, build_level: %d, ошибка: %s",
                user_id, build_type, build_level, tostring(price_err)))
        return nil, price_err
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
            string.format("[services/grid/build/buy.lua] Оплата строительства не выполнена. user_id: %d, build_type: %d, build_level: %d, ошибка: %s",
                user_id, build_type, build_level, tostring(pay_err)))
        return nil, pay_err
    end

    logs:write("info",
        string.format("[services/grid/build/buy.lua] Ресурсы и энергия списаны. user_id: %d, build_type: %d, build_level: %d",
            user_id, build_type, build_level))

    return true
end

return buy