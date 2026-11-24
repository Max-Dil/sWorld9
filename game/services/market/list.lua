-- game/services/market/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local resource_type_id = require("states.resource.type_id")

local list = function (user_id, resource, max_price)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/market/list.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local resource_id = resource_type_id[type(resource) == "string" and resource or ""]

    if resource_id == nil or resource_id > resource_type_id.gold then
        logs:write("warning", string.format(
            "[services/market/list.lua] Неизвестный ресурс. user_id: %d, ресурс: %s",
                user_id, tostring(resource)))
        return nil, "market.resource_invalid"
    end

    if max_price ~= nil and (type(max_price) ~= "number" or max_price % 1 ~= 0 or max_price < 1 or max_price > 1000000) then
        logs:write("warning", string.format(
            "[services/market/list.lua] Некорректная максимальная цена. user_id: %d, max_price: %s",
                user_id, tostring(max_price)))
        return nil, "market.price_invalid"
    end

    local price = max_price or 1000000

    local stmt, err = sqlite:prepare([[
        SELECT market_lots.id, market_lots.seller_id, market_lots.resource_id,
            market_lots.price, market_lots.amount, users.username
        FROM market_lots
        LEFT JOIN users ON users.id = market_lots.seller_id
        WHERE market_lots.resource_id = ?
            AND market_lots.amount > 0
            AND market_lots.price <= ?
        ORDER BY market_lots.price ASC, market_lots.id ASC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/market/list.lua] Не удалось подготовить запрос лотов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "market.list_failed"
    end

    stmt:bind_values(resource_id, price, 200)

    local lots = {}

    for row in stmt:nrows() do
        local lot_id = row.id
        local lot_price = row.price
        local lot_amount = row.amount

        if type(lot_id) == "number" and lot_id % 1 == 0 and lot_id >= 1
            and type(lot_price) == "number" and lot_price % 1 == 0 and lot_price >= 1
            and type(lot_amount) == "number" and lot_amount % 1 == 0 and lot_amount > 0 then
            lots[#lots + 1] = {
                id = lot_id,
                seller_id = row.seller_id,
                username = type(row.username) == "string" and row.username or nil,
                resource_id = resource_id,
                price = lot_price,
                amount = lot_amount
            }
        else
            logs:write("warning", string.format(
                "[services/market/list.lua] Некорректная строка лота. user_id: %d, ресурс: %s, id: %s, price: %s, amount: %s",
                    user_id, resource, tostring(lot_id), tostring(lot_price), tostring(lot_amount)))
        end
    end

    return {
        total = #lots,
        lots = lots
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return list