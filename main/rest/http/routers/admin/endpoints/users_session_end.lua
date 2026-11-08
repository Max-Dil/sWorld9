-- main/rest/http/routers/admin/endpoints/users_session_end.lua
local session_end = require("services.user.session.end")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local users_session_end = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.admin.endpoints.users_session_end] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid", message = t("user.id_invalid")})
    end

    local result, err = session_end(user_id)
    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.admin.endpoints.users_session_end] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "session.end_failed", message = t(err or "session.end_failed")})
    end

    return res:status(200):json({ok = true})
end

return users_session_end
