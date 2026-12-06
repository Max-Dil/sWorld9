-- game/rest/http/routers/internal/endpoints/backup_snapshot.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local snapshot_latest = require("services.backup.snapshot.latest")

local backup_snapshot = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            string.format("[game/rest/http/routers/internal/endpoints/backup_snapshot.lua] Не задан INTERNAL_SECRET. Host: %s",
                host))
        return res:status(500):json({code = "backup.secret_not_configured"})
    end

    local token = req.headers["x-internal-token"]

    if type(token) ~= "string" or token ~= secret then
        logs:write("warning",
            string.format("[game/rest/http/routers/internal/endpoints/backup_snapshot.lua] Не валидный внутренний токен. Host: %s, тип: %s",
                host, type(token)))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local snapshot, err = snapshot_latest()

    if not snapshot then
        logs:write("warning",
            string.format("[game/rest/http/routers/internal/endpoints/backup_snapshot.lua] Готового снимка базы нет. код: %s, Host: %s",
                tostring(err), host))
        return res:status(404):json({code = err or "backup.snapshot_not_found"})
    end

    logs:write("info",
        string.format("[game/rest/http/routers/internal/endpoints/backup_snapshot.lua] Снимок базы отдан. файл: %s, Host: %s",
            snapshot.name, host))

    res:set_header("Content-Disposition", string.format("attachment; filename=\"%s\"", snapshot.name))

    return res:status(200):send_file(snapshot.path, "application/octet-stream")
end

return backup_snapshot