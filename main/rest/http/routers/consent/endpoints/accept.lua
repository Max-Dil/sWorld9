-- main/rest/http/routers/consent/endpoints/accept.lua
local accept_terms = require("services.consent.accept_terms")
local set_captcha = require("services.consent.set_captcha")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local accept = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id or user_id == 0 then
        logs:write("warning",
            string.format("[main/rest/http/routers/consent/endpoints/accept.lua] Принятие согласия без аккаунта. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        body = {}
    end

    if body.captcha_telemetry ~= nil and type(body.captcha_telemetry) ~= "boolean" then
        logs:write("warning",
            string.format("[main/rest/http/routers/consent/endpoints/accept.lua] Не корректный флаг телеметрии. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "consent.telemetry_invalid"})
    end

    local user_agent = req.headers["user-agent"]

    local ok_terms, terms_err = accept_terms(user_id, host, user_agent)
    if not ok_terms then
        logs:write("error",
            string.format("[main/rest/http/routers/consent/endpoints/accept.lua] Не удалось зафиксировать согласие с условиями: %s. user_id: %d, Host: %s",
                tostring(terms_err), user_id, host))
        return res:status(500):json({code = terms_err or "consent.record_failed"})
    end

    if body.captcha_telemetry ~= nil then
        local ok_captcha, captcha_err = set_captcha(user_id, body.captcha_telemetry, host, user_agent)
        if not ok_captcha then
            logs:write("error",
                string.format("[main/rest/http/routers/consent/endpoints/accept.lua] Не удалось зафиксировать согласие на телеметрию: %s. user_id: %d, Host: %s",
                    tostring(captcha_err), user_id, host))
            return res:status(500):json({code = captcha_err or "consent.record_failed"})
        end
    end

    logs:write("info",
        string.format("[main/rest/http/routers/consent/endpoints/accept.lua] Согласие принято. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({ok = true})
end

return accept