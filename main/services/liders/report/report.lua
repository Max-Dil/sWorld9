-- main/services/liders/report/report.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local constants = require("services.liders.report.constants")
local validate = require("services.liders.report.validate")
local check_server = require("services.liders.report.check_server")
local upsert_chunk = require("services.liders.report.upsert_chunk")

local report = function (server_id, players)
    local invalid = validate(server_id, players)

    if invalid then
        return nil, invalid
    end

    local server_err = check_server(server_id)

    if server_err then
        return nil, server_err
    end

    local now_utc = os.date("!%Y-%m-%dT%H:%M:%SZ")
    local upserted = 0

    local ok, err = postgres:transaction(function (conn)
        for from = 1, #players, constants.INSERT_CHUNK do
            local to = math.min(from + constants.INSERT_CHUNK - 1, #players)
            upserted = upserted + upsert_chunk(conn, server_id, players, from, to, now_utc)
        end

        return true
    end)

    if not ok then
        logs:write("error",
            string.format("[main/services/liders/report/report.lua] Ошибка сохранения ценностей. server_id: %d, error: %s",
                server_id, tostring(err)))
        return nil, "liders.report_failed"
    end

    logs:write("info",
        string.format("[main/services/liders/report/report.lua] Ценности сохранены. server_id: %d, игроков: %d",
            server_id, upserted))

    return upserted
end

return report