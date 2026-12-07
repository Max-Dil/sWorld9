-- game/rest/middleware/admin_static.lua
local session_get_profile = require("services.main.session.get_profile")
local logs = require("luhtp.logs")

local ADMIN_FILES = {
    ["/admin.html"] = true,
    ["/admin-lua.html"] = true,
    ["/admin-sql.html"] = true,
    ["/admin-bots.html"] = true,
    ["/admin-studio.html"] = true,
    ["/js/pages/admin.js"] = true,
    ["/js/pages/admin-lua.js"] = true,
    ["/js/pages/admin-sql.js"] = true,
    ["/js/pages/admin-bots.js"] = true,
    ["/js/pages/admin-studio.js"] = true,
    ["/js/game/studio/scene.js"] = true,
    ["/js/game/studio/renderer.js"] = true,
    ["/js/game/studio/player.js"] = true,
    ["/js/game/studio/recorder.js"] = true,
    ["/js/game/studio/audio.js"] = true,
    ["/css/pages/admin.css"] = true,
    ["/css/pages/admin-bots.css"] = true,
    ["/css/pages/admin-studio.css"] = true
}

local get_cookie_token = function (header)
    if type(header) ~= "string" or header == "" then
        return nil
    end

    for pair in header:gmatch("[^;]+") do
        local name, value = pair:match("^%s*(.-)%s*=%s*(.-)%s*$")

        if name == "auth_token" and value ~= "" then
            return value
        end
    end

    return nil
end

local get_token = function (req)
    local header = req.headers.authorization

    if header then
        if string.sub(header, 1, 7) ~= "Bearer " then
            return nil
        end

        local token = string.sub(header, 8)

        if token == "" or #token > 43 then
            return nil
        end

        return token
    end

    return get_cookie_token(req.headers.cookie)
end

local deny = function (res)
    return res:status(404):send("Not Found")
end

local check_admin = function (token)
    local user, err = session_get_profile(token)

    if not user then
        return nil, err
    end

    if user.is_admin ~= true then
        return false, nil
    end

    return true, nil
end

local serve_admin_static = function (req, res, next_mw)
    if req.method ~= "GET" then
        return next_mw()
    end

    local path = req.path or ""

    if not ADMIN_FILES[path] then
        return next_mw()
    end

    local host = req.headers["x-real-ip"] or "unknown"
    local token = get_token(req)

    if not token then
        logs:write("warning", string.format(
            "[rest/middleware/admin_static] Запрос админ-файла без токена сессии. path: %s, ip: %s",
                path, host))
        return deny(res)
    end

    local allowed, err = check_admin(token)

    if err then
        logs:write("error", string.format(
            "[rest/middleware/admin_static] Ошибка проверки прав администратора. path: %s, ip: %s, error: %s",
                path, host, tostring(err)))
        return deny(res)
    end

    if not allowed then
        logs:write("warning", string.format(
            "[rest/middleware/admin_static] Доступ запрещён. path: %s, ip: %s",
                path, host))
        return deny(res)
    end

    logs:write("info", string.format(
        "[rest/middleware/admin_static] Админ-файл отдан. path: %s, ip: %s",
            path, host))

    next_mw()
end

return serve_admin_static