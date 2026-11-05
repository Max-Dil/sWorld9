-- main/rest/http/routers/server/endpoints/auth.lua
local temp_auth = require("services.server.temp_auth")
local logs = require("luhtp.logs")

local auth = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local code = req.params.code

    if type(code) ~= "string" or code == "" or #code > 64 then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.auth] Не валидный код авторизации. Host: %s",
                host))
        return res:status(400):json({message = "Не валидный код авторизации"})
    end

    local token, err = temp_auth(code)

    if not token then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.auth] Не удалось обменять код на сессию. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({message = err or "Неверный или истёкший код"})
    end

    logs:write("info", string.format(
        "[main.rest.http.routers.server.endpoints.auth] Код обменян на сессию. Host: %s",
            host))

    return res:status(200):json({token = token})
end

return auth