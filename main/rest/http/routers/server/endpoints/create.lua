-- main/rest/http/routers/server/endpoints/create.lua
local server_create = require("services.server.create")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local create = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/create.lua] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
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
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/create.lua] Не удалось создать сервер. error: %s, Host: %s",
                tostring(err), host))
        return res:status(400):json({code = err or "server.create_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/create.lua] Сервер создан. server_id: %s, Host: %s",
            tostring(server.id), host))

    return res:status(200):json({server = server})
end

return create