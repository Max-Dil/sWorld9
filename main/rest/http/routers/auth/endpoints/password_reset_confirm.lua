-- main/rest/http/routers/auth/endpoints/password_reset_confirm.lua
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")
local reset_confirm = require("services.email.reset_confirm")

local CODE_STATUS = {
    ["email.ticket_invalid"] = 400,
    ["user.password_not_string"] = 400,
    ["user.password_min_length"] = 400,
    ["user.password_max_length"] = 400,
    ["user.password_hash_failed"] = 500,
    ["user.password_update_failed"] = 500,
    ["user.not_found"] = 400,
    ["email.store_failed"] = 500,
    ["common.redis_error"] = 500
}

local password_reset_confirm = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_confirm] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if type(body.ticket) ~= "string" or body.ticket == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_confirm] Не передан тикет. Host: %s",
                host))
        return res:status(400):json({code = "email.ticket_invalid"})
    end

    if type(body.password) ~= "string" or body.password == "" then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_confirm] Не передан пароль. Host: %s",
                host))
        return res:status(400):json({code = "user.password_not_string"})
    end

    local ok, err = reset_confirm(body.ticket, body.password)

    if not ok then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.password_reset_confirm] Сброс пароля отклонён. error: %s, Host: %s",
                tostring(err), host))
        return res:status(CODE_STATUS[err] or 400):json({code = err or "user.password_update_failed"})
    end

    logs:write("info", string.format(
        "[main.rest.http.routers.auth.endpoints.password_reset_confirm] Пароль сброшен. Host: %s",
            host))

    return res:status(200):json({ok = true, code = "auth.reset_done"})
end

return password_reset_confirm