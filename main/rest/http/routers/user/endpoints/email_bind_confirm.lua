-- main/rest/http/routers/user/endpoints/email_bind_confirm.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local mask_email = require("libs.mask_email")
local bind_confirm = require("services.email.bind_confirm")
local error_status = require("rest.http.error_status")

local email_bind_confirm = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id == 0 then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Гостевой аккаунт. Host: %s",
                host))
        return res:status(403):json({code = "user.guest_forbidden"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.code) ~= "string" or body.code == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Не передан код. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "email.code_required"})
    end

    local row, err = bind_confirm(user_id, body.code)

    if not row then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Код привязки отклонён. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(error_status.email_bind_confirm[err] or 400):json({code = err or "email.code_invalid"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/user/endpoints/email_bind_confirm.lua] Почта привязана. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({
        ok = true,
        email = mask_email(row.email),
        code = "email.bound"
    })
end

return email_bind_confirm