-- main/rest/http/routers/server/endpoints/connect.lua
local auth_temp = require("services.server.auth_temp")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local connect = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local token = req.token
    local user_id = req.user_id

    if not token or not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.connect] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    local code, err = auth_temp(token)

    if not code then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.connect] Не удалось создать код авторизации. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "server.connect_code_failed", message = t(err or "server.connect_code_failed")})
    end

    logs:write("info", string.format(
        "[main.rest.http.routers.server.endpoints.connect] Код авторизации создан. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({code = code})
end

return connect