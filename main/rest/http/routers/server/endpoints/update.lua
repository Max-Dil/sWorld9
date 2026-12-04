-- main/rest/http/routers/server/endpoints/update.lua
local server_update = require("services.server.update")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local update = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/update.lua] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    local server_id = tonumber(req.params.id)

    if not server_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/update.lua] Не валидный id сервера. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "server.id_invalid"})
    end

    local server, err = server_update(server_id, body)

    if not server then
        logs:write("error",
            string.format("[main/rest/http/routers/server/endpoints/update.lua] Не удалось обновить сервер. id: %d, error: %s, Host: %s",
                server_id, tostring(err), host))
        return res:status(400):json({code = err or "server.update_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/update.lua] Сервер обновлён. server_id: %d, Host: %s",
            server_id, host))

    return res:status(200):json({server = server})
end

return update