-- main/rest/http/routers/auth/endpoints/login.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local user_get_id = require("services.user.get_id")
local user_verify = require("services.user.verify")
local session_create = require("services.user.session.create")
local admin_is_admin = require("services.admin.is_admin")
local admin_verify_master = require("services.admin.verify_master")
local captcha_guard = require("rest.http.captcha_guard")
local session_constants = require("services.user.session.constants")
local read_json = require("libs.json_body")

local login = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" or not body.identifier or not body.password then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua] Логин и пароль обязательны Host: %s",
                host))
        return res:status(400):json({code = "auth.login_password_required"})
    end

    if type(body.identifier) ~= "string" or type(body.password) ~= "string" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua] Логин и пароль должны быть строками Host: %s",
                host))
        return res:status(400):json({code = "auth.login_password_required"})
    end

    if not captcha_guard(req, res, host) then
        return
    end

    luhtp.sleep(math.random(1, 500))

    local user_id, err = user_get_id(body.identifier)
    if not user_id then
        if err == "user.not_found" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/login.lua] Пользователь не найден. identifier: %s, Host: %s",
                    tostring(body.identifier), host))
            scram_pbkdf2(body.password, "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", 6767)
            return res:status(401):json({code = "auth.invalid_login"})
        end

        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua](1) Error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err})
    end

    local is_valid, valid_err = user_verify(user_id, body.password)
    if not is_valid then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua](2) Error: %s, Host: %s",
                tostring(valid_err), host))
        return res:status(401):json({code = "auth.invalid_login"})
    end

    local is_admin, admin_err = false, nil

    if user_id ~= 0 then
        is_admin, admin_err = admin_is_admin(user_id)
    end

    if admin_err then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua](3) Ошибка проверки прав администратора. user_id: %d, error: %s, Host: %s",
                user_id, tostring(admin_err), host))
        return res:status(500):json({code = admin_err})
    end

    if is_admin then
        local key = body.admin_key

        if type(key) ~= "string" or key == "" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/login.lua] Вход администратора без ключа. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(401):json({code = "auth.invalid_login"})
        end

        local key_valid, key_err = admin_verify_master(key)
        if not key_valid then
            if key_err then
                logs:write("error",
                    string.format("[main/rest/http/routers/auth/endpoints/login.lua](4) Error: %s, user_id: %d, Host: %s",
                        tostring(key_err), user_id, host))
                return res:status(500):json({code = key_err})
            end

            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/login.lua] Неверный ключ админки. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(401):json({code = "auth.invalid_login"})
        end
    end

    local token, session_err = session_create(user_id)
    if not token then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/login.lua](5) Error: %s, Host: %s",
                tostring(session_err), host))
        return res:status(500):json({code = session_err})
    end

    res:set_header("Set-Cookie", string.format(
        "%s=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=%d",
            session_constants.COOKIE_NAME, token, session_constants.COOKIE_MAX_AGE))

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/login.lua] Успешный вход. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({
        token = token,
        is_admin = is_admin == true,
        code = "auth.welcome"
    })
end

return login