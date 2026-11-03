-- main/rest/http/routers/auth/register.lua
local logs = require("luhtp.logs")

local register = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = req:json()

    return res:status(200):json({ok = true})
end

return register