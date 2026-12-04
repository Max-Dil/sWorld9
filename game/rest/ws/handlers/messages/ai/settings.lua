-- game/rest/ws/handlers/messages/ai/settings.lua
local logs = require("luhtp.logs")
local ai_settings_set_userdata = require("services.ai.settings.set_userdata")

local settings = function (result, data, ws)
    local user_id = ws.user_id
    local conversation_id = data.conversation_id
    local include_userdata = data.include_userdata

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/settings.lua] Некорректный id диалога. user_id: %d, тип: %s",
                user_id, type(conversation_id)))
        result.error = "ai.conversation_invalid"
        return
    end

    if type(include_userdata) ~= "boolean" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/settings.lua] Некорректный флаг данных игрока. user_id: %d, тип: %s",
                user_id, type(include_userdata)))
        result.error = "ai.settings_invalid"
        return
    end

    local ok, err = ai_settings_set_userdata(user_id, conversation_id, include_userdata)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/ai/settings.lua] Не удалось изменить настройку. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(err)))
        result.error = err or "ai.settings_failed"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/ai/settings.lua] Настройка ИИ-чата изменена. user_id: %d, conversation_id: %d, include_userdata: %s",
            user_id, conversation_id, tostring(include_userdata)))
end

return settings