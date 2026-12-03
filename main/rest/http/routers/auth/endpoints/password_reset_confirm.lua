-- main/rest/http/routers/auth/endpoints/password_reset_confirm.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local reset_confirm = require("services.email.reset_confirm")
local error_status = require("rest.http.error_status")

local password_reset_confirm = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_confirm.lua] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.ticket) ~= "string" or body.ticket == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_confirm.lua] Не передан тикет. Host: %s",
                host))
        return res:status(400):json({code = "email.ticket_invalid"})
    end

    if type(body.password) ~= "string" or body.password == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_confirm.lua] Не передан пароль. Host: %s",
                host))
        return res:status(400):json({code = "user.password_not_string"})
    end

    local ok, err = reset_confirm(body.ticket, body.password)

    if not ok then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_confirm.lua] Сброс пароля отклонён. error: %s, Host: %s",
                tostring(err), host))
        return res:status(error_status.password_reset_confirm[err] or 400):json({code = err or "user.password_update_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/password_reset_confirm.lua] Пароль сброшен. Host: %s",
            host))

    return res:status(200):json({ok = true, code = "auth.reset_done"})
end

return password_reset_confirm