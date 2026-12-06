-- game/rest/http/routers/internal/endpoints/backup_status.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local snapshot_status = require("services.backup.snapshot.status")
local snapshot_latest = require("services.backup.snapshot.latest")

local backup_status = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            string.format("[game/rest/http/routers/internal/endpoints/backup_status.lua] Не задан INTERNAL_SECRET. Host: %s",
                host))
        return res:status(500):json({code = "backup.secret_not_configured"})
    end

    local token = req.headers["x-internal-token"]

    if type(token) ~= "string" or token ~= secret then
        logs:write("warning",
            string.format("[game/rest/http/routers/internal/endpoints/backup_status.lua] Не валидный внутренний токен. Host: %s, тип: %s",
                host, type(token)))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local status = snapshot_status()

    if not status then
        logs:write("error",
            string.format("[game/rest/http/routers/internal/endpoints/backup_status.lua] Не удалось получить статус снимка. Host: %s",
                host))
        return res:status(500):json({code = "backup.status_failed"})
    end

    local snapshot = snapshot_latest()

    logs:write("info",
        string.format("[game/rest/http/routers/internal/endpoints/backup_status.lua] Статус бекапов отдан. активен: %s, снимок: %s, Host: %s",
            tostring(status.active), snapshot and snapshot.name or "нет", host))

    return res:status(200):json({
        active = status.active,
        percent = status.percent,
        pages = status.pages,
        pages_done = status.pages_done,
        started_at = status.started_at,
        snapshot = snapshot and snapshot.name or nil
    })
end

return backup_status