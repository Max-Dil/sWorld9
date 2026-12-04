-- game/rest/ws/handlers/messages/clans/create.lua
local logs = require("luhtp.logs")
local clans_create = require("services.clans.create")

local create = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/create.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local name = data.name

    if type(name) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/create.lua] Некорректное название клана. user_id: %d, тип: %s",
                user_id, type(name)))
        result.error = "clans.name_invalid"
        return
    end

    local res, err = clans_create(user_id, name)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/create.lua] Клан не создан. user_id: %d, name: %s, код: %s",
                user_id, tostring(data.name), tostring(err)))
        result.error = err or "clans.create_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/create.lua] Клан создан. user_id: %d, clan_id: %d",
            user_id, res))
end

return create