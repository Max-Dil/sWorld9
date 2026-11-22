-- game/rest/ws/handlers/messages/clans/demote.lua
local logs = require("luhtp.logs")
local clans_demote = require("services.clans.demote")

local demote = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/demote.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_demote(user_id, data.user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/demote.lua] Снятие не выполнено. user_id: %d, target_id: %s, код: %s",
                user_id, tostring(data.user_id), tostring(err)))
        result.error = err or "clans.demote_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/demote.lua] Заместитель снят. user_id: %d, target_id: %d",
            user_id, res.target_id))
end

return demote