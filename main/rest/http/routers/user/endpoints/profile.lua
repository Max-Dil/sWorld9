-- main/rest/http/routers/user/endpoints/profile.lua
local user_get_data = require("services.user.get_data")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local profile = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.profile] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    local user, err = user_get_data(user_id)

    if not user then
        logs:write("error", string.format(
            "[main.rest.http.routers.user.endpoints.profile] Не удалось получить профиль. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(404):json({code = err or "user.not_found", message = t(err or "user.not_found")})
    end

    return res:status(200):json(user)
end

return profile