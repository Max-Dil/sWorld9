-- main/services/captcha/verify/post.lua
local httpc = require("httpc")
local cjson = require("cjson")
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.captcha.verify.constants")
local get_timeout = require("services.captcha.verify.get_timeout")

local post = function (path, payload, host)
    local base = config.get("CAPTCHA_URL")
    local body, encode_err = cjson.encode(payload)
    if not body then
        logs:write("error",
            string.format("[main/services/captcha/verify/post.lua] Ошибка кодирования JSON запроса. path: %s, error: %s",
                path, tostring(encode_err)))
        return nil, "captcha.unavailable"
    end

    local response, err = httpc.request({
        url = base .. path,
        method = "POST",
        headers = {["Content-Type"] = "application/json"},
        body = body,
        timeout_ms = get_timeout(),
        max_body_bytes = constants.MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error",
            string.format("[main/services/captcha/verify/post.lua] Сервис капчи недоступен. path: %s, host: %s, error: %s",
                path, tostring(host), tostring(err)))
        return nil, "captcha.unavailable"
    end

    return response
end

return post