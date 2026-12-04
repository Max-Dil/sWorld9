-- game/rest/ws/handlers/messages/market/list.lua
local logs = require("luhtp.logs")
local market_list = require("services.market.list")

local list = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/list.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local resource = data.resource
    local max_price = data.max_price

    if type(resource) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/list.lua] Некорректный ресурс. user_id: %d, ресурс: %s",
                user_id, tostring(resource)))
        result.error = "market.resource_invalid"
        return
    end

    if max_price ~= nil and (type(max_price) ~= "number" or max_price % 1 ~= 0 or max_price < 1 or max_price > 1000000) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/list.lua] Некорректная максимальная цена. user_id: %d, max_price: %s",
                user_id, tostring(max_price)))
        result.error = "market.price_invalid"
        return
    end

    local res, err = market_list(user_id, resource, max_price)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/list.lua] Ошибка получения списка лотов. user_id: %d, ресурс: %s, код: %s",
                user_id, tostring(resource), tostring(err)))
        result.error = err or "market.list_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/list.lua] Список лотов получен. user_id: %d, ресурс: %s, лотов: %d",
            user_id, tostring(resource), #res))
end

return list