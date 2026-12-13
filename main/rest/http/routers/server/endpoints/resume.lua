-- main/rest/http/routers/server/endpoints/resume.lua
local resume_get = require("services.user.resume.get")
local resume_clear = require("services.user.resume.clear")
local server_get = require("services.server.get")
local session_touch = require("services.user.session.touch")
local session_constants = require("services.user.session.constants")
local logs = require("luhtp.logs")

local resume = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local token = req.token
    local user_id = req.user_id

    if not token or not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/resume.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id <= 0 then
        return res:status(200):json({server = nil})
    end

    local server_id, resume_err = resume_get(user_id)

    if resume_err then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/resume.lua] Не удалось получить сервер для продолжения. user_id: %d, error: %s, Host: %s",
                user_id, tostring(resume_err), host))

        if resume_err == "resume.invalid_value" then
            resume_clear(user_id)
            return res:status(200):json({server = nil})
        end

        return res:status(500):json({code = resume_err})
    end

    if not server_id then
        return res:status(200):json({server = nil})
    end

    local server, server_err = server_get(server_id)

    if not server then
        if server_err == "server.not_found" then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/resume.lua] Сервер для продолжения не найден. user_id: %d, server_id: %d, Host: %s",
                    user_id, server_id, host))
            resume_clear(user_id)
            return res:status(200):json({server = nil})
        end

        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/resume.lua] Не удалось получить сервер для продолжения. user_id: %d, server_id: %d, error: %s, Host: %s",
                user_id, server_id, tostring(server_err), host))
        return res:status(500):json({code = server_err or "server.get_failed"})
    end

    local touched, touch_err = session_touch(token, user_id)

    if not touched then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/resume.lua] Не удалось продлить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(touch_err), host))

        if touch_err == "session.not_found" or touch_err == "session.expired" then
            return res:status(401):json({code = touch_err})
        end

        return res:status(500):json({code = touch_err or "session.touch_failed"})
    end

    res:set_header("Set-Cookie", string.format(
        "%s=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=%d",
            session_constants.COOKIE_NAME, token, session_constants.COOKIE_MAX_AGE))
    res:set_header("Cache-Control", "no-store")

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/resume.lua] Сервер для продолжения отдан. user_id: %d, server_id: %d, Host: %s",
            user_id, server_id, host))

    return res:status(200):json({server = server})
end

return resume