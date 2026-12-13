-- main/rest/http/routers/server/endpoints/connect.lua
local auth_temp = require("services.server.auth_temp.auth_temp")
local server_get = require("services.server.get")
local user_get_data = require("services.user.get_data")
local logs = require("luhtp.logs")

local connect = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local token = req.token
    local user_id = req.user_id

    if not token or not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/connect.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local server_id

    if req.query.server_id ~= nil then
        server_id = tonumber(req.query.server_id)

        if not server_id or server_id % 1 ~= 0 or server_id < 1 then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/connect.lua] Не валидный server_id. server_id: %s, Host: %s",
                    tostring(req.query.server_id), host))
            return res:status(400):json({code = "server.server_id_invalid"})
        end
    end

    if server_id then
        local server, server_err = server_get(server_id)

        if not server then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/connect.lua] Сервер не найден. server_id: %d, error: %s, Host: %s",
                    server_id, tostring(server_err), host))
            return res:status(400):json({code = server_err or "server.not_found"})
        end

        if server.is_premium then
            local user, user_err = user_get_data(user_id)

            if not user then
                logs:write("error",
                    string.format("[main/rest/http/routers/server/endpoints/connect.lua] Не удалось проверить премиум игрока. user_id: %d, error: %s, Host: %s",
                        user_id, tostring(user_err), host))
                return res:status(400):json({code = user_err or "user.get_failed"})
            end

            if not user.is_premium then
                logs:write("warning",
                    string.format("[main/rest/http/routers/server/endpoints/connect.lua] Премиум сервер закрыт для игрока. user_id: %d, server_id: %d, Host: %s",
                        user_id, server_id, host))
                return res:status(403):json({code = "server.premium_required"})
            end
        end
    end

    local code, err = auth_temp(token, server_id)

    if not code then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/connect.lua] Не удалось создать код авторизации. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(500):json({code = err or "server.connect_code_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/connect.lua] Код авторизации создан. user_id: %d, server_id: %s, Host: %s",
            user_id, tostring(server_id), host))

    return res:status(200):json({code = code})
end

return connect