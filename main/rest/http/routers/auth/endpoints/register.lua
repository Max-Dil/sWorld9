-- main/rest/http/routers/auth/endpoints/register.lua
local user_create = require("services.user.create")
local logs = require("luhtp.logs")

local register = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = req:json()

    ---@diagnostic disable-next-line: redundant-parameter
    local result, err = user_create(body.username, body.password, host)
    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.register] Error: %s Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err})
    end

    return res:status(200):json({ok = true})
end

return register