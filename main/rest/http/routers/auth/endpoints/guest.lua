-- main/rest/http/routers/auth/endpoints/guest.lua
local guest_limit = require("services.user.guest_limit")
local session_create = require("services.user.session.create")
local user_constants = require("services.user.constants")
local session_constants = require("services.user.session.constants")
local age_check = require("services.user.age_check")
local guest_record = require("services.consent.guest_record")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local guest = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local body = read_json(req)

    if type(body) ~= "table" then
        body = {}
    end

    local age_ok, age_err = age_check(body.age_confirmed, host)
    if not age_ok then
        if age_err == "user.age_too_young" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Гостевая сессия отклонена по возрасту. Host: %s",
                    host))
            return res:status(403):json({code = age_err})
        end

        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Некорректное подтверждение возраста для гостевой сессии: %s. Host: %s",
                tostring(age_err), host))
        return res:status(400):json({code = age_err})
    end

    local allowed, limit_err = guest_limit(host)
    if not allowed then
        if limit_err == "auth.guest_limit" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Превышен лимит гостевых сессий. Host: %s",
                    host))
            return res:status(429):json({code = limit_err})
        end

        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Ошибка проверки лимита гостевых сессий: %s. Host: %s",
                tostring(limit_err), host))
        return res:status(500):json({code = limit_err or "session.create_failed"})
    end

    local token, session_err = session_create(user_constants.GUEST_USER_ID)
    if not token then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Не удалось создать гостевую сессию. error: %s, Host: %s",
                tostring(session_err), host))
        return res:status(500):json({code = session_err})
    end

    res:set_header("Set-Cookie", string.format(
        "%s=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=%d",
            session_constants.COOKIE_NAME, token, session_constants.COOKIE_MAX_AGE))

    local ok_consent, consent_err = guest_record(token, host, req.headers["user-agent"])
    if not ok_consent then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Не удалось зафиксировать согласие гостевой сессии: %s. Host: %s",
                tostring(consent_err), host))
    end

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/guest.lua] Гостевая сессия создана. Host: %s",
            host))

    return res:status(200):json({
        token = token,
        username = user_constants.GUEST_USERNAME,
        code = "auth.guest_welcome"
    })
end

return guest