-- main/rest/http/routers/user/endpoints/email_bind_request.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local mask_email = require("libs.mask_email")
local captcha_guard = require("rest.http.routers.auth.endpoints.captcha_guard")
local bind_request = require("services.email.bind_request")

local CODE_STATUS = {
    ["user.email_not_string"] = 400,
    ["user.email_required"] = 400,
    ["user.email_too_long"] = 400,
    ["user.email_invalid"] = 400,
    ["email.bind_limit"] = 429,
    ["email.not_configured"] = 503,
    ["email.send_failed"] = 502,
    ["email.store_failed"] = 500,
    ["common.redis_error"] = 500
}

local email_bind_request = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_request] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id == 0 then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_request] Гостевой аккаунт. Host: %s",
                host))
        return res:status(403):json({code = "user.guest_forbidden"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_request] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.email) ~= "string" or body.email == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_request] Не передана почта. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.email_required"})
    end

    if not captcha_guard(req, res, host, true) then
        return
    end

    local ok, err = bind_request(user_id, body.email)

    if not ok then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_request] Запрос привязки отклонён. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(CODE_STATUS[err] or 500):json({code = err or "email.send_failed"})
    end

    return res:status(200):json({
        ok = true,
        email = mask_email(body.email),
        code = "email.code_sent"
    })
end

return email_bind_request