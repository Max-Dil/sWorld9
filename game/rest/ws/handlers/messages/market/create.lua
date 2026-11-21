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

    local res, err = market_create(user_id, data.resource, data.amount, data.price)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/create.lua] Выставление товара не выполнено. user_id: %d, ресурс: %s, amount: %s, price: %s, код: %s",
                user_id, tostring(data.resource), tostring(data.amount), tostring(data.price), tostring(err)))
        result.error = err or "market.create_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/create.lua] Товар выставлен. user_id: %d, лот: %d",
            user_id, res.id))
end

return create