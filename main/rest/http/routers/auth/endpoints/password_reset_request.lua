-- main/rest/http/routers/auth/endpoints/password_reset_request.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local captcha_guard = require("rest.http.captcha_guard")
local reset_request = require("services.email.reset_request.reset_request")
local error_status = require("rest.http.error_status")

local password_reset_request = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_request.lua] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.identifier) ~= "string" or body.identifier == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_request.lua] Не передан логин. Host: %s",
                host))
        return res:status(400):json({code = "auth.login_password_required"})
    end

    if not captcha_guard(req, res, host, true) then
        return
    end

    local ok, err = reset_request(body.identifier, host)

    if not ok then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_request.lua] Запрос сброса отклонён. error: %s, Host: %s",
                tostring(err), host))
        return res:status(error_status.password_reset_request[err] or 500):json({code = err or "email.send_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/password_reset_request.lua] Запрос сброса пароля отправлен. Host: %s",
            host))

    return res:status(200):json({ok = true, code = "auth.reset_sent"})
end

return password_reset_request