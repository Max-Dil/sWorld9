-- main/rest/http/routers/server/endpoints/exit.lua
local resume_clear = require("services.user.resume.clear")
local session_end = require("services.user.session.end")
local session_constants = require("services.user.session.constants")
local logs = require("luhtp.logs")

local exit = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local token = req.token
    local user_id = req.user_id

    if not token or not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/exit.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id > 0 then
        local cleared, clear_err = resume_clear(user_id)

        if not cleared then
            logs:write("error",
                string.format("[main/rest/http/routers/server/endpoints/exit.lua] Не удалось удалить сервер для продолжения. user_id: %d, error: %s, Host: %s",
                    user_id, tostring(clear_err), host))
        end
    end

    local ended, end_err = session_end(user_id, token)

    if not ended then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/exit.lua] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(end_err), host))
        return res:status(500):json({code = end_err or "session.end_failed"})
    end

    res:set_header("Set-Cookie", string.format(
        "%s=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0",
            session_constants.COOKIE_NAME))

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/exit.lua] Игрок вышел из игры. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({ok = true})
end

return exit