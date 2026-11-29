-- game/rest/ws/handlers/messages/clans/invite_create.lua
local logs = require("luhtp.logs")
local clans_invite_create = require("services.clans.invite_create")

local invite_create = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/invite_create.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_invite_create(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/invite_create.lua] Ссылка не создана. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.invite_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/invite_create.lua] Пригласительная ссылка создана. user_id: %d",
            user_id))
end

return invite_create