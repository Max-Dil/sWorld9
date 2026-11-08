-- main/rest/http/routers/auth/endpoints/login.lua
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")
local luhtp = require("luhtp.init")
local user_get_id = require("services.user.get_id")
local user_verify = require("services.user.verify")
local session_create = require("services.user.session.create")

local login = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local body = req:json()

    if not body.identifier or not body.password then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.login] Логин и пароль обязательны Host: %s",
                host))
        return res:status(400):json({code = "auth.login_password_required", message = t("auth.login_password_required")})
    end

    local user_id, err = user_get_id(body.identifier)
    if not user_id then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](1) Error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err, message = t(err)})
    end

    luhtp.sleep(math.random(1, 500))

    local is_valid, valid_err = user_verify(user_id, body.password)
    if not is_valid then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](2) Error: %s, Host: %s",
                tostring(valid_err), host))
        return res:status(401):json({code = "auth.user_not_found", message = t("auth.user_not_found")})
    end

    local token, session_err = session_create(user_id)
    if not token then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](3) Error: %s, Host: %s",
                tostring(session_err), host))
        return res:status(500):json({code = session_err, message = t(session_err)})
    end

    return res:status(200)
        :json({
            token = token,
            message = t("auth.welcome", {name = body.identifier})
        })
end

return login