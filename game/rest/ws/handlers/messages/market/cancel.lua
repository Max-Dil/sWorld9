-- game/rest/ws/handlers/messages/market/cancel.lua
local logs = require("luhtp.logs")
local market_cancel = require("services.market.cancel")

local cancel = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/cancel.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = market_cancel(user_id, data.lot_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/cancel.lua] Отмена лота не выполнена. user_id: %d, lot_id: %s, код: %s",
                user_id, tostring(data.lot_id), tostring(err)))
        result.error = err or "market.cancel_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/cancel.lua] Лот отменён. user_id: %d, lot_id: %d, возврат: %d",
            user_id, res.id, res.refund))
end

return cancel