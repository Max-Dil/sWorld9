-- main/rest/http/routers/server/endpoints/remove.lua
local server_remove = require("services.server.remove")
local logs = require("luhtp.logs")

local remove = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local server_id = tonumber(req.params.id)

    if not server_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.remove] Не валидный id сервера. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({message = "Не валидный id сервера"})
    end

    local result, err = server_remove(server_id)

    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.remove] Не удалось удалить сервер. id: %d, error: %s, Host: %s",
                server_id, tostring(err), host))
        return res:status(400):json({message = err or "Не удалось удалить сервер"})
    end

    return res:status(200):json({ok = true})
end

return remove
