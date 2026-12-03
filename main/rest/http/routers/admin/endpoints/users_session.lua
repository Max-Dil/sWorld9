-- main/rest/http/routers/admin/endpoints/users_session.lua
local session_get_token = require("services.user.session.get_token")
local logs = require("luhtp.logs")

local users_session = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_session.lua] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid"})
    end

    local token, err = session_get_token(user_id)
    if err then
        logs:write("error",
            string.format("[main/rest/http/routers/admin/endpoints/users_session.lua] Ошибка получения сессии. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/admin/endpoints/users_session.lua] Статус сессии отдан. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({
        user_id = user_id,
        active = token ~= nil
    })
end

return users_session