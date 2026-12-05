-- main/rest/http/routers/auth/endpoints/admin_key.lua
local admin_is_admin = require("services.admin.is_admin")
local admin_verify_master = require("services.admin.verify_master")
local admin_issue_key = require("services.admin.issue_key")
local config = require("libs.config")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local admin_key = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id or user_id == 0 then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Запрос ключа без авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    local is_admin, admin_err = admin_is_admin(user_id)
    if admin_err then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Ошибка проверки прав. user_id: %d, error: %s, Host: %s",
                user_id, tostring(admin_err), host))
        return res:status(500):json({code = admin_err})
    end

    if not is_admin then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Пользователь не администратор. user_id: %d, Host: %s",
                user_id, host))
        return res:status(403):json({code = "common.access_denied"})
    end

    local key_valid, key_err = admin_verify_master(body.admin_key)
    if not key_valid then
        if key_err then
            logs:write("error",
                string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Ошибка проверки мастер-ключа: %s. user_id: %d, Host: %s",
                    tostring(key_err), user_id, host))
            return res:status(500):json({code = key_err})
        end

        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Неверный мастер-ключ. user_id: %d, Host: %s",
                user_id, host))
        return res:status(401):json({code = "auth.invalid_login"})
    end

    local key, issue_err, ttl = admin_issue_key(user_id, host, req.headers["user-agent"])
    if not key then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Не удалось выдать ключ администратора: %s. user_id: %d, Host: %s",
                tostring(issue_err), user_id, host))
        return res:status(500):json({code = issue_err or "admin.key_issue_failed"})
    end

    local flags = "; Path=/; HttpOnly; SameSite=Strict"

    if config.get_bool("ADMIN_COOKIE_SECURE") ~= false then
        flags = flags .. "; Secure"
    end

    res:set_header("Set-Cookie", string.format("admin_key=%s%s; Max-Age=%d", key, flags, ttl))

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/admin_key.lua] Ключ администратора выдан. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({ok = true, expires_in = ttl})
end

return admin_key