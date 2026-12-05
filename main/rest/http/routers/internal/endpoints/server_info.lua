-- main/rest/http/routers/internal/endpoints/server_info.lua
local config = require("libs.config")
local mask = require("libs.mask")
local server_get = require("services.server.get")
local logs = require("luhtp.logs")

local server_info = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            string.format("[main/rest/http/routers/internal/endpoints/server_info.lua] Не задан INTERNAL_SECRET. Host: %s",
                host))
        return res:status(500):json({code = "server.secret_not_configured"})
    end

    local token = req.headers["x-internal-token"]

    if type(token) ~= "string" or token ~= secret then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/server_info.lua] Не валидный внутренний токен. Host: %s, токен: %s",
                host, type(token) == "string" and mask(token) or tostring(token)))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local server_id = tonumber(req.params.id)

    if not server_id or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/server_info.lua] Не валидный server_id. server_id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "server.server_id_invalid"})
    end

    local server, err = server_get(server_id)

    if not server then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/server_info.lua] Сервер не отдан. server_id: %d, error: %s, Host: %s",
                server_id, tostring(err), host))
        return res:status(404):json({code = err or "server.not_found"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/internal/endpoints/server_info.lua] Данные сервера отданы. server_id: %d, is_premium: %s, Host: %s",
            server_id, tostring(server.is_premium), host))

    return res:status(200):json({
        id = server.id,
        mode = server.mode,
        name = server.name,
        is_premium = server.is_premium
    })
end

return server_info