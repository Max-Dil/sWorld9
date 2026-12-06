-- game/rest/http/routers/internal/endpoints/backup_archive.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local archive_create = require("services.backup.archive.create")

local backup_archive = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            string.format("[game/rest/http/routers/internal/endpoints/backup_archive.lua] Не задан INTERNAL_SECRET. Host: %s",
                host))
        return res:status(500):json({code = "backup.secret_not_configured"})
    end

    local token = req.headers["x-internal-token"]

    if type(token) ~= "string" or token ~= secret then
        logs:write("warning",
            string.format("[game/rest/http/routers/internal/endpoints/backup_archive.lua] Не валидный внутренний токен. Host: %s, тип: %s",
                host, type(token)))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local path, err = archive_create()

    if not path then
        logs:write("warning",
            string.format("[game/rest/http/routers/internal/endpoints/backup_archive.lua] Архив бекапа не собран. код: %s, Host: %s",
                tostring(err), host))

        if err == "backup.snapshot_not_found" then
            return res:status(404):json({code = err})
        end

        return res:status(500):json({code = err or "backup.archive_failed"})
    end

    local name = path:match("[^/]+$") or "backup.zip"

    logs:write("info",
        string.format("[game/rest/http/routers/internal/endpoints/backup_archive.lua] Архив бекапа отдан. файл: %s, Host: %s",
            name, host))

    res:set_header("Content-Disposition", string.format("attachment; filename=\"%s\"", name))

    return res:status(200):send_file(path, "application/zip")
end

return backup_archive