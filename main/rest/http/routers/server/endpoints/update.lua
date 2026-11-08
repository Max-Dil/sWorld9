-- main/rest/http/routers/server/endpoints/update.lua
local server_update = require("services.server.update")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local update = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local body = req:json()

    if not body then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.update] Пустое тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body", message = t("common.empty_body")})
    end

    local server_id = tonumber(req.params.id)

    if not server_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.server.endpoints.update] Не валидный id сервера. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "server.id_invalid", message = t("server.id_invalid")})
    end

    local fields = {}

    if body.mode ~= nil then fields.mode = body.mode end
    if body.name ~= nil then fields.name = body.name end
    if body.domain ~= nil then fields.domain = body.domain end
    if body.host ~= nil then fields.host = body.host end
    if body.port ~= nil then fields.port = body.port end
    if body.max_players ~= nil then fields.max_players = body.max_players end
    if body.is_premium ~= nil then fields.is_premium = body.is_premium end

    local server, err = server_update(server_id, fields)

    if not server then
        logs:write("error", string.format(
            "[main.rest.http.routers.server.endpoints.update] Не удалось обновить сервер. id: %d, error: %s, Host: %s",
                server_id, tostring(err), host))
        return res:status(400):json({code = err or "server.update_failed", message = t(err or "server.update_failed")})
    end

    return res:status(200):json({server = server})
end

return update