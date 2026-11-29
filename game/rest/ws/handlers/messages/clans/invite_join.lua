-- game/rest/ws/handlers/messages/clans/invite_join.lua
local logs = require("luhtp.logs")
local clans_invite_join = require("services.clans.invite_join")

local invite_join = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/invite_join.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local token = type(data) == "table" and data.token or nil

    local res, err = clans_invite_join(user_id, token)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/invite_join.lua] Вход по ссылке не выполнен. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.invite_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/invite_join.lua] Вход по ссылке выполнен. user_id: %d, клан: %s",
            user_id, res))
end

return invite_join