-- game/services/market/my.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local resource_type_id = require("states.resource.type_id")

local my = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/market/my.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT id, resource_id, price, amount
        FROM market_lots
        WHERE seller_id = ? AND amount > 0
        ORDER BY resource_id ASC, price ASC, id ASC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/market/my.lua] Не удалось подготовить запрос своих лотов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "market.my_failed"
    end

    stmt:bind_values(user_id)

    local lots = {}

    for row in stmt:nrows() do
        local lot_id = row.id
        local resource_id = row.resource_id
        local price = row.price
        local amount = row.amount

        if type(lot_id) == "number" and lot_id % 1 == 0 and lot_id >= 1
            and type(resource_id) == "number" and resource_id >= 0 and resource_id <= resource_type_id.gold
            and type(price) == "number" and price % 1 == 0 and price >= 1
            and type(amount) == "number" and amount % 1 == 0 and amount > 0 then
            lots[#lots + 1] = {
                id = lot_id,
                resource_id = resource_id,
                price = price,
                amount = amount
            }
        else
            logs:write("warning", string.format(
                "[services/market/my.lua] Некорректная строка лота. user_id: %d, id: %s, resource_id: %s, price: %s, amount: %s",
                    user_id, tostring(lot_id), tostring(resource_id), tostring(price), tostring(amount)))
        end
    end

    return {
        total = #lots,
        lots = lots
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return my