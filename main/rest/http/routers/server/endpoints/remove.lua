-- main/rest/http/routers/server/endpoints/remove.lua
local server_remove = require("services.server.remove")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local remove = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))

    local server_id = tonumber(req.params.id)

    if not server_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.remove] Не валидный id сервера. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "server.id_invalid", message = t("server.id_invalid")})
    end

    local result, err = server_remove(server_id)

    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.remove] Не удалось удалить сервер. id: %d, error: %s, Host: %s",
                server_id, tostring(err), host))
        return res:status(400):json({code = err or "server.remove_failed", message = t(err or "server.remove_failed")})
    end

    return res:status(200):json({ok = true})
end

return remove
