-- main/rest/http/routers/consent/endpoints/status.lua
local consent_status = require("services.consent.status")
local logs = require("luhtp.logs")

local status = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/consent/endpoints/status.lua] Запрос статуса согласия без авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local result, err = consent_status(user_id)
    if not result then
        logs:write("error",
            string.format("[main/rest/http/routers/consent/endpoints/status.lua] Не удалось получить статус согласия: %s. user_id: %d, Host: %s",
                tostring(err), user_id, host))
        return res:status(500):json({code = err or "consent.status_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/consent/endpoints/status.lua] Статус согласия отдан. user_id: %d, required: %s, Host: %s",
            user_id, tostring(result.required), host))

    return res:status(200):json(result)
end

return status