-- main/rest/middleware/admin.lua
local admin_is_admin = require("services.admin.is_admin")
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
        return res:status(401):json({message = "Не авторизован"})
    end

    local allowed, err = admin_is_admin(user_id)

    if not allowed then
        if err then
            logs:write("error", string.format(
                "[rest/middleware/admin] Ошибка проверки прав. user_id: %d, error: %s",
                    user_id, tostring(err)))
            return res:status(500):json({message = err})
        end

        logs:write("warning", string.format(
            "[rest/middleware/admin] Доступ запрещён. user_id: %d, path: %s",
                user_id, path))
        return res:status(403):json({message = "Доступ запрещён"})
    end

    next()
end

return admin
