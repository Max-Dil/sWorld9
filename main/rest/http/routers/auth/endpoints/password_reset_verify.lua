-- main/rest/http/routers/auth/endpoints/password_reset_verify.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local reset_verify = require("services.email.reset_verify.reset_verify")
local error_status = require("rest.http.error_status")

local password_reset_verify = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_verify.lua] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.identifier) ~= "string" or body.identifier == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_verify.lua] Не передан логин. Host: %s",
                host))
        return res:status(400):json({code = "email.code_invalid"})
    end

    if type(body.code) ~= "string" or body.code == "" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_verify.lua] Не передан код. Host: %s",
                host))
        return res:status(400):json({code = "email.code_required"})
    end

    local reset_ticket, err = reset_verify(body.identifier, body.code, host)

    if not reset_ticket then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/password_reset_verify.lua] Код отклонён. error: %s, Host: %s",
                tostring(err), host))
        return res:status(error_status.password_reset_verify[err] or 400):json({code = err or "email.code_invalid"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/password_reset_verify.lua] Код подтверждён, выдан тикет. Host: %s",
            host))

    return res:status(200):json({ok = true, ticket = reset_ticket})
end

return password_reset_verify