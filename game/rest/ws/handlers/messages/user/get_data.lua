-- game/rest/ws/handlers/messages/user/get_data.lua
local user_get = require("services.user.get")
local logs = require("luhtp.logs")

local get_data = function (result, _, ws)
    local user_id = ws.user_id

    local user_data, err = user_get(user_id)
    if not user_data then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/user/get_data.lua] Не удалось получить данные пользователя: %s",
                tostring(err)))
        result.error = err
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/user/get_data.lua] Данные пользователя отправлены. user_id: %s",
            tostring(user_id)))

    result.data = user_data
end

return get_data