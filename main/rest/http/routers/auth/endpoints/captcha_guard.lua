-- main/rest/http/routers/auth/endpoints/captcha_guard.lua
local logs = require("luhtp.logs")
local captcha_verify = require("services.captcha.verify")
local trusted_ip = require("services.captcha.trusted_ip")

local CODE_STATUS = {
    ["captcha.required"] = 403,
    ["captcha.invalid"] = 403,
    ["captcha.unavailable"] = 503
}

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

    logs:write("warning", string.format(
        "[main.rest.http.routers.auth.endpoints.captcha_guard] Капча отклонена. host: %s, error: %s",
            tostring(host), tostring(err)))

    res:status(CODE_STATUS[err] or 403):json({code = err})
    return nil
end

return guard