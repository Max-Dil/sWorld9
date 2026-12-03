-- main/rest/http/routers/user/endpoints/email_get.lua
local logs = require("luhtp.logs")
local user_get_email = require("services.user.get_email")

local email_get = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_get.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    if user_id == 0 then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/email_get.lua] Гостевой аккаунт. Host: %s",
                host))
        return res:status(403):json({code = "user.guest_forbidden"})
    end

    local email, err = user_get_email(user_id)

    if email == nil then
        logs:write("error",
            string.format("[main/rest/http/routers/user/endpoints/email_get.lua] Не удалось получить почту. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "user.get_failed"})
    end

    res:set_header("Cache-Control", "no-store")

    logs:write("info",
        string.format("[main/rest/http/routers/user/endpoints/email_get.lua] Почта получена. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({email = email})
end

return email_get