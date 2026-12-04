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

    local name = data.name
    local private = data.private

    if name ~= nil and type(name) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/settings.lua] Некорректное название клана. user_id: %d, тип: %s",
                user_id, type(name)))
        result.error = "clans.name_invalid"
        return
    end

    if private ~= nil and type(private) ~= "boolean" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/settings.lua] Некорректный флаг приватности. user_id: %d, тип: %s",
                user_id, type(private)))
        result.error = "clans.private_invalid"
        return
    end

    local res, err = clans_settings(user_id, name, private)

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