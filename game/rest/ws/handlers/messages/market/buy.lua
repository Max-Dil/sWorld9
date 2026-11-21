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

    local res, err = market_buy(user_id, data.lot_id, data.amount)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/buy.lua] Покупка не выполнена. user_id: %d, lot_id: %s, amount: %s, код: %s",
                user_id, tostring(data.lot_id), tostring(data.amount), tostring(err)))
        result.error = err or "market.buy_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/buy.lua] Покупка выполнена. user_id: %d, lot_id: %d, осталось: %d",
            user_id, res.id, res.remaining))
end

return buy