-- game/rest/ws/handlers/messages/market/create.lua
local logs = require("luhtp.logs")
local market_create = require("services.market.create")

local create = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local resource = data.resource
    local amount = data.amount
    local price = data.price

    if type(resource) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Некорректный ресурс. user_id: %d, ресурс: %s",
                user_id, tostring(resource)))
        result.error = "market.resource_invalid"
        return
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Некорректное количество товара. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        result.error = "market.amount_invalid"
        return
    end

    if type(price) ~= "number" or price % 1 ~= 0 or price < 1 or price > 1000000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Некорректная цена товара. user_id: %d, price: %s",
                user_id, tostring(price)))
        result.error = "market.price_invalid"
        return
    end

    local res, err = market_create(user_id, resource, amount, price)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Выставление товара не выполнено. user_id: %d, ресурс: %s, amount: %s, price: %s, код: %s",
                user_id, tostring(resource), tostring(amount), tostring(price), tostring(err)))
        result.error = err or "market.create_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/create.lua] Товар выставлен. user_id: %d, лот: %d",
            user_id, res))
end

return create