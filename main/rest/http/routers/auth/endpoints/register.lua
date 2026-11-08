-- main/rest/http/routers/auth/endpoints/register.lua
local user_create = require("services.user.create")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local register = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local body = req:json()

    local result, err = user_create(body.username, body.password, host)
    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.register] Error: %s Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err, message = t(err)})
    end

    return res:status(200):json({ok = true})
end

return register