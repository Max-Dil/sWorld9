-- main/rest/http/routers/server/endpoints/auth.lua
local temp_auth = require("services.server.temp_auth")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local auth = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local code = req.params.code

    if type(code) ~= "string" or code == "" or #code > 64 then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.auth] Не валидный код авторизации. Host: %s",
                host))
        return res:status(400):json({code = "auth.invalid_code", message = t("auth.invalid_code")})
    end

    local token, err = temp_auth(code)

    if not token then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.auth] Не удалось обменять код на сессию. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "auth.code_invalid_or_expired", message = t(err or "auth.code_invalid_or_expired")})
    end

    logs:write("info", string.format(
        "[main.rest.http.routers.server.endpoints.auth] Код обменян на сессию. Host: %s",
            host))

    return res:status(200):json({token = token})
end

return auth