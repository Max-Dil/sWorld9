-- main/rest/http/routers/internal/endpoints/liders_report.lua
local config = require("libs.config")
local mask = require("libs.mask")
local liders_report = require("services.liders.report.report")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local liders_report_endpoint = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            string.format("[main/rest/http/routers/internal/endpoints/liders_report.lua] Не задан INTERNAL_SECRET. Host: %s",
                host))
        return res:status(500):json({code = "liders.secret_not_configured"})
    end

    local token = req.headers["x-internal-token"]

    if type(token) ~= "string" or token ~= secret then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/liders_report.lua] Не валидный внутренний токен. Host: %s, токен: %s",
                host, type(token) == "string" and mask(token) or tostring(token)))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/liders_report.lua] Пустое или не валидное тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    local upserted, err = liders_report(body.server_id, body.players)

    if not upserted then
        logs:write("warning",
            string.format("[main/rest/http/routers/internal/endpoints/liders_report.lua] Батч отклонён. server_id: %s, код: %s, Host: %s",
                tostring(body.server_id), tostring(err), host))
        return res:status(400):json({code = err or "liders.report_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/internal/endpoints/liders_report.lua] Отчёт рейтинга обновлён. updated: %d, Host: %s",
            upserted, host))

    return res:status(200):json({updated = upserted})
end

return liders_report_endpoint