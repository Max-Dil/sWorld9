-- main/rest/http/routers/user/endpoints/email_bind_confirm.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local mask_email = require("libs.mask_email")
local bind_confirm = require("services.email.bind_confirm")

local CODE_STATUS = {
    ["email.code_required"] = 400,
    ["email.code_invalid"] = 400,
    ["email.code_expired"] = 400,
    ["email.too_many_attempts"] = 429,
    ["user.email_taken"] = 409,
    ["user.email_update_failed"] = 500,
    ["user.not_found"] = 400,
    ["email.store_failed"] = 500,
    ["common.redis_error"] = 500
}

local email_bind_confirm = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_confirm] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id == 0 then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_confirm] Гостевой аккаунт. Host: %s",
                host))
        return res:status(403):json({code = "user.guest_forbidden"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_confirm] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.code) ~= "string" or body.code == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_confirm] Не передан код. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "email.code_required"})
    end

    local row, err = bind_confirm(user_id, body.code)

    if not row then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.email_bind_confirm] Код привязки отклонён. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(CODE_STATUS[err] or 400):json({code = err or "email.code_invalid"})
    end

    logs:write("info", string.format(
        "[main.rest.http.routers.user.endpoints.email_bind_confirm] Почта привязана. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({
        ok = true,
        email = mask_email(row.email),
        code = "email.bound"
    })
end

return email_bind_confirm