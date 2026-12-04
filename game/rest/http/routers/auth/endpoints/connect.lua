-- game/rest/http/routers/auth/endpoints/connect.lua
local session_exchange_code = require("services.main.session.exchange_code")
local logs = require("luhtp.logs")

local connect = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local code = req.params.code

    if type(code) ~= "string" or code == "" or #code > 64 then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/connect.lua] Не валидный код авторизации. Host: %s",
                host))
        return res:status(400):json({code = "auth.invalid_code"})
    end

    local token, user, err = session_exchange_code(code)

    if not token or not user then
        logs:write("warning",
            string.format("[game/rest/http/routers/auth/endpoints/connect.lua] Не удалось получить сессию. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "auth.session_failed"})
    end

    logs:write("info",
        string.format("[game/rest/http/routers/auth/endpoints/connect.lua] Сессия получена. user_id: %d, Host: %s",
            user.id, host))

    res:set_header("Set-Cookie", string.format(
        "auth_token=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=86400",
            token))

    return res:status(200):json({
        token = token,
        user = user
    })
end

return connect