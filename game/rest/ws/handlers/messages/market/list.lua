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

    local res, err = market_list(user_id, data.resource, data.max_price)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/list.lua] Ошибка получения списка лотов. user_id: %d, ресурс: %s, код: %s",
                user_id, tostring(data.resource), tostring(err)))
        result.error = err or "market.list_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/list.lua] Список лотов получен. user_id: %d, ресурс: %s, лотов: %d",
            user_id, tostring(data.resource), res.total))
end

return list