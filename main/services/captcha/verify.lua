-- main/services/captcha/verify.lua
local httpc = require("httpc")
local cjson = require("cjson")
local config = require("libs.config")
local logs = require("luhtp.logs")
local trusted_ip = require("services.captcha.trusted_ip")

local DEFAULT_TIMEOUT_MS = 3000
local MAX_FIELD_LENGTH = 256
local MAX_RESPONSE_BYTES = 65536

local get_timeout = function ()
    local value = config.get_number("CAPTCHA_TIMEOUT_MS")
    if not value or value < 1 then
        return DEFAULT_TIMEOUT_MS
    end
    return value
end

local post = function (path, payload, host)
    local base = config.get("CAPTCHA_URL")
    local body, encode_err = cjson.encode(payload)
    if not body then
        logs:write("error", string.format(
            "[services/captcha/verify.lua] Ошибка кодирования JSON запроса. path: %s, error: %s",
                path, tostring(encode_err)))
        return nil, "captcha.unavailable"
    end

    local response, err = httpc.request({
        url = base .. path,
        method = "POST",
        headers = {["Content-Type"] = "application/json"},
        body = body,
        timeout_ms = get_timeout(),
        max_body_bytes = MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error", string.format(
            "[services/captcha/verify.lua] Сервис капчи недоступен. path: %s, host: %s, error: %s",
                path, tostring(host), tostring(err)))
        return nil, "captcha.unavailable"
    end

    return response
end

local verify = function (token, signature, host)
    if not trusted_ip.is_enabled() then
        return true
    end

    if type(token) ~= "string" or token == "" or #token > MAX_FIELD_LENGTH
        or type(signature) ~= "string" or signature == "" or #signature > MAX_FIELD_LENGTH then
        logs:write("warning", string.format(
            "[services/captcha/verify.lua] Капча не передана. host: %s", tostring(host)))
        return nil, "captcha.required"
    end

    local response, err = post("/api/captcha/validate", {token = token, signature = signature}, host)
    if not response then
        return nil, err
    end

    local ok, data = pcall(cjson.decode, response.body)
    if not ok or type(data) ~= "table" then
        logs:write("error", string.format(
            "[services/captcha/verify.lua] Некорректный ответ сервиса капчи. host: %s, status: %s",
                tostring(host), tostring(response.status)))
        return nil, "captcha.unavailable"
    end

    if response.status ~= 200 or data.success ~= true then
        logs:write("warning", string.format(
            "[services/captcha/verify.lua] Капча не прошла валидацию. host: %s, status: %s, error: %s",
                tostring(host), tostring(response.status), tostring(data.error)))
        return nil, "captcha.invalid"
    end

    post("/api/captcha/invalidate", {token = token}, host)

    trusted_ip.add(host)

    logs:write("info", string.format(
        "[services/captcha/verify.lua] Капча пройдена. host: %s", tostring(host)))

    return true
end

return verify