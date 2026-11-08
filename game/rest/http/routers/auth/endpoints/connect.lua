-- game/rest/http/routers/auth/endpoints/connect.lua
local session = require("services.main.session")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local connect = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local code = req.params.code

    if type(code) ~= "string" or code == "" or #code > 64 then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.connect] Не валидный код авторизации. Host: %s",
                host))
        return res:status(400):json({code = "auth.invalid_code", message = t("auth.invalid_code")})
    end

    local token, user, err = session.exchange_code(code)

    if not token or not user then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.connect] Не удалось получить сессию. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "auth.session_failed", message = t(err or "auth.session_failed")})
    end

    logs:write("info", string.format(
        "[game.rest.http.routers.auth.endpoints.connect] Сессия получена. user_id: %d, Host: %s",
            user.id, host))

    return res:status(200):json({
        token = token,
        user = user
    })
end

return connect