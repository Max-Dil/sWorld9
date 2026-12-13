-- game/rest/ws/handlers/messages/user/exit.lua
local main_logout = require("services.main.session.logout")
local logs = require("luhtp.logs")

local exit = function (result, _, ws)
    local user_id = ws.user_id
    local token = ws.token

    if not token then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/user/exit.lua] Нет токена сессии для выхода. user_id: %s",
                tostring(user_id)))
        result.error = "auth.not_authorized"
        return
    end

    local ok, err = main_logout(token)

    if not ok then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/user/exit.lua] Не удалось завершить сессию. user_id: %s, ошибка: %s",
                tostring(user_id), tostring(err)))
        result.error = err or "session.end_failed"
        return
    end

    result.data = {ok = true}

    logs:write("info",
        string.format("[rest/ws/handlers/messages/user/exit.lua] Игрок вышел из игры. user_id: %s",
            tostring(user_id)))
end

return exit