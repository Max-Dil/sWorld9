-- game/rest/ws/handlers/messages/market/my.lua
local logs = require("luhtp.logs")
local market_my = require("services.market.my")

local my = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/my.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = market_my(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/my.lua] Ошибка получения своих лотов. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "market.my_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/my.lua] Свои лоты получены. user_id: %d, лотов: %d",
            user_id, res.total))
end

return my