-- main/rest/http/routers/auth/endpoints/password_reset_verify.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local reset_verify = require("services.email.reset_verify")

local CODE_STATUS = {
    ["email.code_invalid"] = 400,
    ["email.code_required"] = 400,
    ["email.code_expired"] = 400,
    ["email.too_many_attempts"] = 429,
    ["email.ticket_invalid"] = 400,
    ["email.store_failed"] = 500,
    ["common.redis_error"] = 500
}

local password_reset_verify = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_verify] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.identifier) ~= "string" or body.identifier == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_verify] Не передан логин. Host: %s",
                host))
        return res:status(400):json({code = "email.code_invalid"})
    end

    if type(body.code) ~= "string" or body.code == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_verify] Не передан код. Host: %s",
                host))
        return res:status(400):json({code = "email.code_required"})
    end

    local reset_ticket, err = reset_verify(body.identifier, body.code, host)

    if not reset_ticket then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_verify] Код отклонён. error: %s, Host: %s",
                tostring(err), host))
        return res:status(CODE_STATUS[err] or 400):json({code = err or "email.code_invalid"})
    end

    return res:status(200):json({ok = true, ticket = reset_ticket})
end

return password_reset_verify