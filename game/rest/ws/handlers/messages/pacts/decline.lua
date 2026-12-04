-- game/rest/ws/handlers/messages/pacts/decline.lua
local logs = require("luhtp.logs")
local pacts_decline = require("services.pacts.decline")

local decline = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/decline.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local pact_id = data.pact_id

    if type(pact_id) ~= "number" or pact_id % 1 ~= 0 or pact_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/decline.lua] Некорректный id заявки. user_id: %d, pact_id: %s",
                user_id, tostring(pact_id)))
        result.error = "pacts.request_invalid"
        return
    end

    local res, err = pacts_decline(user_id, pact_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/pacts/decline.lua] Заявка не отклонена. user_id: %d, pact_id: %s, код: %s",
                user_id, tostring(pact_id), tostring(err)))
        result.error = err or "pacts.decline_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/pacts/decline.lua] Заявка отклонена. user_id: %d, заявка: %d",
            user_id, pact_id))
end

return decline