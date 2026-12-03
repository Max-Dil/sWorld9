-- main/rest/http/routers/user/endpoints/profile.lua
local user_get_data = require("services.user.get_data")
local mask_email = require("libs.mask_email")
local logs = require("luhtp.logs")

local profile = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/profile.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local user, err = user_get_data(user_id)

    if not user then
        logs:write("error",
            string.format("[main/rest/http/routers/user/endpoints/profile.lua] Не удалось получить профиль. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(404):json({code = err or "user.not_found"})
    end

    if type(user.email) == "string" and user.email ~= "" then
        user.email = mask_email(user.email)
    else
        user.email = nil
    end

    res:set_header("Cache-Control", "no-store")

    logs:write("info",
        string.format("[main/rest/http/routers/user/endpoints/profile.lua] Профиль отдан. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json(user)
end

return profile