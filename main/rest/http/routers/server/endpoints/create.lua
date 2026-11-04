-- main/rest/http/routers/server/endpoints/create.lua
local server_create = require("services.server.create")
local logs = require("luhtp.logs")

local create = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = req:json()

    if not body then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.create] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({message = "Пустое тело запроса"})
    end

    local server, err = server_create(
        body.mode,
        body.name,
        body.host,
        body.port,
        body.domain,
        body.max_players,
        body.is_premium
    )

    if not server then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.create] Не удалось создать сервер. error: %s, Host: %s",
                tostring(err), host))
        return res:status(400):json({message = err or "Не удалось создать сервер"})
    end

    return res:status(200):json({server = server})
end

return create