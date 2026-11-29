-- main/rest/http/routers/auth/endpoints/guest.lua
local guest_limit = require("services.user.guest_limit")
local session_create = require("services.user.session.create")
local logs = require("luhtp.logs")

local GUEST_USER_ID = 0
local GUEST_USERNAME = "Guest"

local guest = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local allowed, limit_err = guest_limit(host)
    if not allowed then
        if limit_err == "auth.guest_limit" then
            return res:status(429):json({code = limit_err})
        end

        return res:status(500):json({code = limit_err or "session.create_failed"})
    end

    local token, session_err = session_create(GUEST_USER_ID)
    if not token then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.guest] Не удалось создать гостевую сессию. error: %s, Host: %s",
                tostring(session_err), host))
        return res:status(500):json({code = session_err})
    end

    res:set_header("Set-Cookie", string.format(
        "auth_token=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=%d",
            token, 86400))

    logs:write("info", string.format(
        "[main.rest.http.routers.auth.endpoints.guest] Гостевая сессия создана. Host: %s",
            host))

    return res:status(200):json({
        token = token,
        username = GUEST_USERNAME,
        code = "auth.guest_welcome"
    })
end

return guest