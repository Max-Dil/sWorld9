-- game/rest/http/routers/internal/internal.lua
local backup_status = require("rest.http.routers.internal.endpoints.backup_status")
local backup_snapshot = require("rest.http.routers.internal.endpoints.backup_snapshot")
local backup_archive = require("rest.http.routers.internal.endpoints.backup_archive")

local internal = function (app)
    local group = app:group("/internal")
    group:get("/backup/status", backup_status)
    group:get("/backup/snapshot", backup_snapshot)
    group:get("/backup/archive", backup_archive)
end

return internal