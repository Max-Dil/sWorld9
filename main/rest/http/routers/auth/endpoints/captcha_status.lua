-- main/rest/http/routers/auth/endpoints/captcha_status.lua
local config = require("libs.config")
local trusted_ip = require("services.captcha.trusted_ip")
local logs = require("luhtp.logs")

local status = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    res:set_header("Cache-Control", "no-store")

    if not trusted_ip.is_enabled() then
        logs:write("info",
            string.format("[main/rest/http/routers/auth/endpoints/captcha_status.lua] Капча отключена. required: false, Host: %s",
                host))
        return res:status(200):json({
            required = false,
            api_base = nil
        })
    end

    local trusted = trusted_ip.has(host)

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/captcha_status.lua] Статус капчи отдан. required: %s, Host: %s",
            tostring(not trusted), host))

    return res:status(200):json({
        required = not trusted,
        api_base = config.get("CAPTCHA_PUBLIC_URL") or config.get("CAPTCHA_URL")
    })
end

return status