-- main/rest/http/routers/auth/endpoints/register.lua
local user_create = require("services.user.create")
local captcha_guard = require("rest.http.routers.auth.endpoints.captcha_guard")
local trusted_ip = require("services.captcha.trusted_ip")
local logs = require("luhtp.logs")

local VALIDATION_CODES = {
    ["user.nickname.not.string"] = true,
    ["user.nickname.length"]= true,
    ["user.nickname.format"]= true,
    ["user.nickname_bot_suffix"]= true,
    ["user.password.not_string"] = true,
    ["user.password.min.length"] = true,
    ["user.password.max.length"] = true
}

local register = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = req:json()

    if not captcha_guard(req, res, host, true) then
        return
    end

    ---@diagnostic disable-next-line: redundant-parameter
    local result, err = user_create(body.username, body.password, host)
    if not result then
        local code = tostring(err)

        if code == "user.nickname_taken" then
            logs:write("warning", string.format(
                "[main.rest.http.routers.auth.endpoints.register] Никнейм уже занят. Host: %s",
                    host))
            return res:status(409):json({code = code})
        end

        if VALIDATION_CODES[code] then
            logs:write("warning", string.format(
                "[main.rest.http.routers.auth.endpoints.register] Некорректные данные: %s. Host: %s",
                    code, host))
            return res:status(400):json({code = code})
        end

        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.register] Error: %s Host: %s",
                code, host))
        return res:status(500):json({code = code})
    end

    trusted_ip.add(host)

    return res:status(200):json({ok = true})
end

return register