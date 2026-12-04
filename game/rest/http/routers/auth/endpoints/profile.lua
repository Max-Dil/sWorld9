-- game/rest/http/routers/auth/endpoints/profile.lua
local session_get_profile = require("services.main.session.get_profile")
local logs = require("luhtp.logs")

local profile = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local header = req.headers.authorization

    if type(header) ~= "string" then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/profile.lua] Не передан заголовок авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if header:sub(1, 7) ~= "Bearer " then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/profile.lua] Не верный формат заголовка авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local token = header:sub(8)

    if token == "" or #token > 43 then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/profile.lua] Не валидный токен сессии. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local user, err = session_get_profile(token)

    if not user then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/profile.lua] Не удалось получить профиль. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "common.not_authorized"})
    end

    logs:write("info",
        string.format("[game/rest/http/routers/auth/endpoints/profile.lua] Профиль получен. user_id: %d, Host: %s",
            user.id, host))

    return res:status(200):json(user)
end

return profile