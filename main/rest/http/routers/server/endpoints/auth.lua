-- main/rest/http/routers/server/endpoints/auth.lua
local temp_auth = require("services.server.temp_auth")
local resume_set = require("services.user.resume.set")
local session_touch = require("services.user.session.touch")
local logs = require("luhtp.logs")

local auth = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local code = req.params.code

    if type(code) ~= "string" or code == "" or #code > 64 then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/auth.lua] Не валидный код авторизации. Host: %s",
                host))
        return res:status(400):json({code = "auth.invalid_code"})
    end

    local token, user_id, server_id, err = temp_auth(code)

    if not token then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/auth.lua] Не удалось обменять код на сессию. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({code = err or "auth.code_invalid_or_expired"})
    end

    local touched, touch_err = session_touch(token, user_id)

    if not touched then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/auth.lua] Не удалось продлить сессию. user_id: %s, error: %s, Host: %s",
                tostring(user_id), tostring(touch_err), host))

        if touch_err == "session.not_found" or touch_err == "session.expired" then
            return res:status(401):json({code = touch_err})
        end
    end

    if server_id and server_id > 0 then
        local saved, save_err = resume_set(user_id, server_id)

        if not saved then
            logs:write("error",
                string.format("[main/rest/http/routers/server/endpoints/auth.lua] Не удалось сохранить сервер для продолжения. user_id: %s, server_id: %s, error: %s, Host: %s",
                    tostring(user_id), tostring(server_id), tostring(save_err), host))
        end
    end

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/auth.lua] Код обменян на сессию. user_id: %s, server_id: %s, Host: %s",
            tostring(user_id), tostring(server_id), host))

    return res:status(200):json({token = token})
end

return auth