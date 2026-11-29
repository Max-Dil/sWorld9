-- game/rest/ws/handlers/messages/clans/settings.lua
local logs = require("luhtp.logs")
local clans_settings = require("services.clans.settings")

local settings = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/settings.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    if type(data) ~= "table" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/settings.lua] Некорректные данные сообщения. user_id: %d",
                user_id))
        result.error = "clans.settings_failed"
        return
    end

    local res, err = clans_settings(user_id, data.name, data.private)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/settings.lua] Настройки не применены. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.settings_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/settings.lua] Настройки клана сохранены. user_id: %d",
            user_id))
end

return settings