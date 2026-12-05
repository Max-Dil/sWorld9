-- main/rest/middleware/admin.lua
local admin_is_admin = require("services.admin.is_admin")
local admin_verify_key = require("services.admin.verify_key")
local cookie = require("libs.cookie")
local logs = require("luhtp.logs")

local admin = function (req, res, next)
    local path = req.path or ""

    if string.sub(path, 1, 7) ~= "/admin/" and path ~= "/admin" then
        return next()
    end

    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[rest/middleware/admin] Не авторизованный доступ к админ-панели. path: %s",
                path))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local allowed, err = admin_is_admin(user_id)

    if not allowed then
        if err then
            logs:write("error", string.format(
                "[rest/middleware/admin] Ошибка проверки прав. user_id: %d, error: %s",
                    user_id, tostring(err)))
            return res:status(500):json({code = err})
        end

        logs:write("warning", string.format(
            "[rest/middleware/admin] Доступ запрещён. user_id: %d, path: %s",
                user_id, path))
        return res:status(403):json({code = "common.access_denied"})
    end

    local key = cookie(req.headers.cookie, "admin_key")

    if type(key) ~= "string" or key == "" then
        logs:write("warning", string.format(
            "[rest/middleware/admin] Запрос к админке без cookie-ключа. user_id: %d, path: %s",
                user_id, path))
        return res:status(401):json({code = "admin.key_required"})
    end

    local key_valid, key_err = admin_verify_key(key, user_id,
        req.headers["x-real-ip"] or "unknown", req.headers["user-agent"])

    if not key_valid then
        if key_err then
            logs:write("error", string.format(
                "[rest/middleware/admin] Ошибка проверки ключа. user_id: %d, path: %s, error: %s",
                    user_id, path, tostring(key_err)))
            return res:status(500):json({code = key_err})
        end

        logs:write("warning", string.format(
            "[rest/middleware/admin] Неверный ключ админки. user_id: %d, path: %s",
                user_id, path))
        return res:status(403):json({code = "admin.key_invalid"})
    end

    next()
end

return admin