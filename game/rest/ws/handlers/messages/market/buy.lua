-- game/rest/ws/handlers/messages/market/buy.lua
local logs = require("luhtp.logs")
local market_buy = require("services.market.buy")

local buy = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/buy.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local lot_id = data.lot_id
    local amount = data.amount

    if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/buy.lua] Некорректный id лота. user_id: %d, lot_id: %s",
                user_id, tostring(lot_id)))
        result.error = "market.lot_invalid"
        return
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/buy.lua] Некорректное количество товара. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        result.error = "market.amount_invalid"
        return
    end

    local res, err = market_buy(user_id, lot_id, amount)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/buy.lua] Покупка не выполнена. user_id: %d, lot_id: %s, amount: %s, код: %s",
                user_id, tostring(lot_id), tostring(amount), tostring(err)))
        result.error = err or "market.buy_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/buy.lua] Покупка выполнена. user_id: %d, lot_id: %d, осталось: %d",
            user_id, lot_id, res))
end

return buy