-- game/rest/ws/handlers/messages/clans/unban.lua
local logs = require("luhtp.logs")
local clans_unban = require("services.clans.unban")

local unban = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/unban.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local target_id = data.user_id

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id == 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/unban.lua] Некорректный id цели. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        result.error = "clans.target_invalid"
        return
    end

    local res, err = clans_unban(user_id, target_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/unban.lua] Разбан не выполнен. user_id: %d, target_id: %s, код: %s",
                user_id, tostring(data.user_id), tostring(err)))
        result.error = err or "clans.unban_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/unban.lua] Игрок разбанен. user_id: %d, target_id: %d",
            user_id, target_id))
end

return unban