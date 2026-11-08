-- game/rest/http/routers/auth/endpoints/profile.lua
local session = require("services.main.session")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local PREFIX = "Bearer "
local MAX_TOKEN_LENGTH = 256

local profile = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local header = req.headers.authorization

    if type(header) ~= "string" then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.profile] Не передан заголовок авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    if header:sub(1, #PREFIX) ~= PREFIX then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.profile] Не верный формат заголовка авторизации. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    local token = header:sub(#PREFIX + 1)

    if token == "" or #token > MAX_TOKEN_LENGTH then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.profile] Не валидный токен сессии. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    local user, err = session.get_profile(token)

    if not user then
        logs:write("warning", string.format(
            "[game.rest.http.routers.auth.endpoints.profile] Не удалось получить профиль. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "common.not_authorized", message = t(err or "common.not_authorized")})
    end

    logs:write("info", string.format(
        "[game.rest.http.routers.auth.endpoints.profile] Профиль получен. user_id: %d, Host: %s",
            user.id, host))

    return res:status(200):json(user)
end

return profile