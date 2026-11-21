-- game/rest/ws/handlers/messages/pacts/outgoing.lua
local logs = require("luhtp.logs")
local pacts_outgoing = require("services.pacts.outgoing")

local outgoing = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/outgoing.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = pacts_outgoing(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/pacts/outgoing.lua] Ошибка получения исходящих заявок. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "pacts.outgoing_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/pacts/outgoing.lua] Исходящие заявки получены. user_id: %d, заявок: %d",
            user_id, res.total))
end

return outgoing