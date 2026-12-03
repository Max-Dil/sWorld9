-- main/rest/http/captcha_guard.lua
local logs = require("luhtp.logs")
local captcha_verify = require("services.captcha.verify")
local trusted_ip = require("services.captcha.trusted_ip")
local error_status = require("rest.http.error_status")

local guard = function (req, res, host, always)
    if not always and trusted_ip.has(host) then
        return true
    end

    local ok, err = captcha_verify(
        req.headers["x-captcha-token"],
        req.headers["x-captcha-signature"],
        host)

    if ok then
        return true
    end

    logs:write("warning",
        string.format("[main/rest/http/captcha_guard.lua] Капча отклонена. host: %s, error: %s",
            tostring(host), tostring(err)))

    res:status(error_status.captcha_guard[err] or 403):json({code = err})
    return nil
end

return guard