-- main/rest/http/routers/server/endpoints/all.lua
local server_get_list = require("services.server.get_list")
local logs = require("luhtp.logs")

local all = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local servers_json, err = server_get_list()

    if not servers_json then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.all] Не удалось получить список серверов. error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({message = err or "Ошибка при получении списка серверов"})
    end

    return res:status(200):json(servers_json)
end

return all
