-- main/rest/http/routers/admin/endpoints/users_session_end.lua
local resume_clear = require("services.user.resume.clear")
local session_end = require("services.user.session.end")
local logs = require("luhtp.logs")

local users_session_end = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_session_end.lua] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid"})
    end

    if user_id > 0 then
        local cleared, clear_err = resume_clear(user_id)

        if not cleared then
            logs:write("error",
                string.format("[main/rest/http/routers/admin/endpoints/users_session_end.lua] Не удалось удалить сервер для продолжения. user_id: %d, error: %s, Host: %s",
                    user_id, tostring(clear_err), host))
        end
    end

    local result, err = session_end(user_id)
    if not result then
        logs:write("error",
            string.format("[main/rest/http/routers/admin/endpoints/users_session_end.lua] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "session.end_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/admin/endpoints/users_session_end.lua] Сессия завершена. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({ok = true})
end

return users_session_end