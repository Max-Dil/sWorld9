-- main/services/captcha/verify/verify.lua
local cjson = require("cjson")
local logs = require("luhtp.logs")
local trusted_ip_is_enabled = require("services.captcha.trusted_ip.is_enabled")
local trusted_ip_add = require("services.captcha.trusted_ip.add")
local constants = require("services.captcha.verify.constants")
local post = require("services.captcha.verify.post")

local verify = function (token, signature, host)
    if not trusted_ip_is_enabled() then
        return true
    end

    if type(token) ~= "string" or token == "" or #token > constants.MAX_FIELD_LENGTH
        or type(signature) ~= "string" or signature == "" or #signature > constants.MAX_FIELD_LENGTH then
        logs:write("warning",
            string.format("[main/services/captcha/verify/verify.lua] Капча не передана. host: %s",
                tostring(host)))
        return nil, "captcha.required"
    end

    local response, err = post("/api/captcha/validate", {token = token, signature = signature}, host)
    if not response then
        return nil, err
    end

    local ok, data = pcall(cjson.decode, response.body)
    if not ok or type(data) ~= "table" then
        logs:write("error",
            string.format("[main/services/captcha/verify/verify.lua] Некорректный ответ сервиса капчи. host: %s, status: %s",
                tostring(host), tostring(response.status)))
        return nil, "captcha.unavailable"
    end

    if response.status ~= 200 or data.success ~= true then
        logs:write("warning",
            string.format("[main/services/captcha/verify/verify.lua] Капча не прошла валидацию. host: %s, status: %s, error: %s",
                tostring(host), tostring(response.status), tostring(data.error)))
        return nil, "captcha.invalid"
    end

    post("/api/captcha/invalidate", {token = token}, host)

    trusted_ip_add(host)

    logs:write("info",
        string.format("[main/services/captcha/verify/verify.lua] Капча пройдена. host: %s",
            tostring(host)))

    return true
end

return verify