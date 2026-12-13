-- main/rest/http/routers/user/endpoints/logout.lua
local resume_clear = require("services.user.resume.clear")
local session_end = require("services.user.session.end")
local session_constants = require("services.user.session.constants")
local logs = require("luhtp.logs")

local logout = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/logout.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id > 0 then
        local cleared, clear_err = resume_clear(user_id)

        if not cleared then
            logs:write("error",
                string.format("[main/rest/http/routers/user/endpoints/logout.lua] Не удалось удалить сервер для продолжения. user_id: %d, error: %s, Host: %s",
                    user_id, tostring(clear_err), host))
        end
    end

    local result, err = session_end(user_id, req.token)
    if not result then
        logs:write("error",
            string.format("[main/rest/http/routers/user/endpoints/logout.lua] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "session.end_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/user/endpoints/logout.lua] Пользователь вышел из системы. user_id: %d, Host: %s",
            user_id, host))

    res:set_header("Set-Cookie", string.format(
        "%s=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0",
            session_constants.COOKIE_NAME))

    return res:status(200):json({ok = true})
end

return logout