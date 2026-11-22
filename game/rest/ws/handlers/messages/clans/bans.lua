-- game/rest/ws/handlers/messages/clans/bans.lua
local logs = require("luhtp.logs")
local clans_bans = require("services.clans.bans")

local bans = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/bans.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_bans(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/bans.lua] Ошибка получения бан-листа. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.bans_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/bans.lua] Бан-лист получен. user_id: %d, записей: %d",
            user_id, res.total))
end

return bans