-- main/rest/http/routers/user/endpoints/profile.lua
local user_get_data = require("services.user.get_data")
local logs = require("luhtp.logs")

local profile = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.profile] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({message = "Не авторизован"})
    end

    local user, err = user_get_data(user_id)

    if not user then
        logs:write("error", string.format(
            "[main.rest.http.routers.user.endpoints.profile] Не удалось получить профиль. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(404):json({message = err or "Пользователь не найден"})
    end

    return res:status(200):json(user)
end

return profile