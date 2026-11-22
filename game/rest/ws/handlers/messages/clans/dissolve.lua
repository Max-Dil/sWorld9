-- game/rest/ws/handlers/messages/clans/dissolve.lua
local logs = require("luhtp.logs")
local clans_dissolve = require("services.clans.dissolve")

local dissolve = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/dissolve.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_dissolve(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/dissolve.lua] Роспуск не выполнен. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.dissolve_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/dissolve.lua] Клан распущен. user_id: %d, clan_id: %d",
            user_id, res.clan_id))
end

return dissolve