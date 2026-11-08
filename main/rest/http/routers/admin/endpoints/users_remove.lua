-- main/rest/http/routers/admin/endpoints/users_remove.lua
local user_remove = require("services.user.remove")
local session_end = require("services.user.session.end")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local users_remove = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.admin.endpoints.users_remove] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid", message = t("user.id_invalid")})
    end

    if req.user_id == user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.admin.endpoints.users_remove] Попытка удалить себя. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.self_remove_forbidden", message = t("user.self_remove_forbidden")})
    end

    local result, err = user_remove(user_id)

    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.admin.endpoints.users_remove] Не удалось удалить пользователя. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(400):json({code = err or "user.remove_failed", message = t(err or "user.remove_failed")})
    end

    local ok_end, end_err = session_end(user_id)
    if not ok_end then
        logs:write("error", string.format(
            "[main.rest.http.routers.admin.endpoints.users_remove] Не удалось завершить сессию. user_id: %d, error: %s, Host: %s",
                user_id, tostring(end_err), host))
    end

    return res:status(200):json({ok = true})
end

return users_remove
