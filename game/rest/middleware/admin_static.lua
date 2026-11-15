-- game/rest/middleware/admin_static.lua
local main_request = require("services.main.request")
local cjson = require("cjson")
local logs = require("luhtp.logs")

local ADMIN_FILES = {
    ["/admin.html"] = true,
    ["/admin-lua.html"] = true,
    ["/admin-sql.html"] = true,
    ["/js/pages/admin.js"] = true,
    ["/js/pages/admin-lua.js"] = true,
    ["/js/pages/admin-sql.js"] = true,
    ["/css/pages/admin.css"] = true
}

local COOKIE_NAME = "auth_token"
local BEARER_PREFIX = "Bearer "
local MAX_TOKEN_LENGTH = 43

local get_cookie_token = function (header)
    if type(header) ~= "string" or header == "" then
        return nil
    end

    for pair in header:gmatch("[^;]+") do
        local name, value = pair:match("^%s*(.-)%s*=%s*(.-)%s*$")

        if name == COOKIE_NAME and value ~= "" then
            return value
        end
    end

    return nil
end

local get_token = function (req)
    local header = req.headers.authorization

    if header then
        if string.sub(header, 1, #BEARER_PREFIX) ~= BEARER_PREFIX then
            return nil
        end

        local token = string.sub(header, #BEARER_PREFIX + 1)

        if token == "" or #token > MAX_TOKEN_LENGTH then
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
    local response, err = main_request("GET", "/user/profile", token)

    if not response then
        return nil, err
    end

    if response.status ~= 200 then
        return nil, "main.profile_status_" .. tostring(response.status)
    end

    local user = cjson.decode(response.body)

    if type(user) ~= "table" or type(user.id) ~= "number" then
        return nil, "main.profile_invalid"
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