-- main/rest/http/routers/consent/endpoints/cookie.lua
local record_cookie = require("services.consent.record_cookie")
local logs = require("luhtp.logs")

local cookie = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if user_id == 0 then
        user_id = nil
    end

    local ok, err = record_cookie(user_id, host, req.headers["user-agent"])
    if not ok then
        logs:write("error",
            string.format("[main/rest/http/routers/consent/endpoints/cookie.lua] Не удалось зафиксировать принятие cookie: %s. Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err or "consent.record_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/consent/endpoints/cookie.lua] Принятие cookie зафиксировано. user_id: %s, Host: %s",
            tostring(user_id), host))

    return res:status(200):json({ok = true})
end

return cookie