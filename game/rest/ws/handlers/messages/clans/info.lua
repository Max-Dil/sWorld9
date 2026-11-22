-- game/rest/ws/handlers/messages/clans/info.lua
local logs = require("luhtp.logs")
local clans_info = require("services.clans.info")

local info = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/info.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_info(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/info.lua] Ошибка получения состояния кланов. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.info_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/info.lua] Состояние кланов получено. user_id: %d, клан: %s",
            user_id, res.clan and tostring(res.clan.id) or "нет"))
end

return info