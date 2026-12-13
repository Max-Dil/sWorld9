-- main/rest/http/routers/admin/endpoints/users_remove.lua
local resume_clear = require("services.user.resume.clear")
local user_remove = require("services.user.remove")
local session_end = require("services.user.session.end")
local logs = require("luhtp.logs")

local users_remove = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid"})
    end

    if req.user_id == user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Попытка удалить себя. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.self_remove_forbidden"})
    end

    local result, err = user_remove(user_id)

    if not result then
        logs:write("error",
            string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Не удалось удалить пользователя. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(400):json({code = err or "user.remove_failed"})
    end

    local ok_end, end_err = session_end(user_id)
    if not ok_end then
        logs:write("error",
            string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(end_err), host))
    end

    local cleared, clear_err = resume_clear(user_id)
    if not cleared then
        logs:write("error",
            string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Не удалось удалить сервер для продолжения. user_id: %d, error: %s, Host: %s",
                user_id, tostring(clear_err), host))
    end

    logs:write("info",
        string.format("[main/rest/http/routers/admin/endpoints/users_remove.lua] Пользователь удалён. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({ok = true})
end

return users_remove