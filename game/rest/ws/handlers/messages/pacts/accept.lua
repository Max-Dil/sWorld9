-- game/rest/ws/handlers/messages/pacts/accept.lua
local logs = require("luhtp.logs")
local pacts_accept = require("services.pacts.accept")

local accept = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/accept.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local pact_id = data.pact_id

    if type(pact_id) ~= "number" or pact_id % 1 ~= 0 or pact_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/accept.lua] Некорректный id заявки. user_id: %d, pact_id: %s",
                user_id, tostring(pact_id)))
        result.error = "pacts.request_invalid"
        return
    end

    local res, err = pacts_accept(user_id, pact_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/pacts/accept.lua] Заявка не принята. user_id: %d, pact_id: %s, код: %s",
                user_id, tostring(pact_id), tostring(err)))
        result.error = err or "pacts.accept_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/pacts/accept.lua] Заявка принята. user_id: %d, заявка: %d",
            user_id, pact_id))
end

return accept