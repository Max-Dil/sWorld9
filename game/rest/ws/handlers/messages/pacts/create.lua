-- game/rest/ws/handlers/messages/pacts/create.lua
local logs = require("luhtp.logs")
local pacts_create = require("services.pacts.create")

local create = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/create.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local target_id = data.target_id
    local days = data.days

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id == 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/create.lua] Некорректный id получателя. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        result.error = "pacts.target_invalid"
        return
    end

    if type(days) ~= "number" or days % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/create.lua] Некорректный срок пакта. user_id: %d, days: %s",
                user_id, tostring(days)))
        result.error = "pacts.days_invalid"
        return
    end

    local res, err = pacts_create(user_id, target_id, days)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/pacts/create.lua] Заявка не отправлена. user_id: %d, target_id: %s, days: %s, код: %s",
                user_id, tostring(target_id), tostring(days), tostring(err)))
        result.error = err or "pacts.create_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/pacts/create.lua] Заявка отправлена. user_id: %d, target_id: %d, заявка: %d",
            user_id, target_id, res))
end

return create