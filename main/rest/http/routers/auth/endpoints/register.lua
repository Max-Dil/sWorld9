-- main/rest/http/routers/auth/endpoints/register.lua
local user_create = require("services.user.create")
local register_limit = require("services.user.register_limit")
local captcha_guard = require("rest.http.captcha_guard")
local trusted_ip_add = require("services.captcha.trusted_ip.add")
local browser = require("libs.browser")
local user_constants = require("services.user.constants")
local consent_accept_terms = require("services.consent.accept_terms")
local consent_set_captcha = require("services.consent.set_captcha")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local register = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local ok_browser, browser_reason = browser(req.headers)
    if not ok_browser then
        local user_agent = tostring(req.headers and req.headers["user-agent"] or "-"):gsub("[%c]", " ")
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Запрос заблокирован: не похож на браузер. host: %s, причина: %s, user_agent: %s",
                host, tostring(browser_reason), user_agent))
        return res:status(403):json({code = "common.browser_only"})
    end

    if not captcha_guard(req, res, host, true) then
        return
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Пустое или некорректное тело запроса. Host: %s",
                host))
        return res:status(400):json({code = "common.empty_body"})
    end

    local allowed, limit_err = register_limit(host)
    if not allowed then
        if limit_err == "auth.register_limit" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/register.lua] Превышен лимит регистраций. Host: %s",
                    host))
            return res:status(429):json({code = limit_err})
        end

        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Ошибка проверки лимита регистраций: %s. Host: %s",
                tostring(limit_err), host))
        return res:status(500):json({code = limit_err or "user.create_failed"})
    end

---@diagnostic disable-next-line: redundant-parameter
    local result, err = user_create(body.username, body.password, host, body.age_confirmed, body.captcha_telemetry)
    if not result then
        local code = tostring(err)

        if code == "user.nickname_taken" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/register.lua] Никнейм уже занят. Host: %s",
                    host))
            return res:status(409):json({code = code})
        end

        if code == "user.age_too_young" then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/register.lua] Отказ по возрасту. Host: %s",
                    host))
            return res:status(403):json({code = code})
        end

        if user_constants.validation_codes[code] then
            logs:write("warning",
                string.format("[main/rest/http/routers/auth/endpoints/register.lua] Некорректные данные: %s. Host: %s",
                    code, host))
            return res:status(400):json({code = code})
        end

        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Error: %s Host: %s",
                code, host))
        return res:status(500):json({code = code})
    end

    trusted_ip_add(host)

    local user_agent = req.headers["user-agent"]

    local ok_consent, consent_err = consent_accept_terms(result, host, user_agent)
    if not ok_consent then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Не удалось зафиксировать согласие с условиями. user_id: %s, error: %s, Host: %s",
                tostring(result), tostring(consent_err), host))
    end

    local ok_captcha, captcha_err = consent_set_captcha(result, body.captcha_telemetry == true, host, user_agent)
    if not ok_captcha then
        logs:write("error",
            string.format("[main/rest/http/routers/auth/endpoints/register.lua] Не удалось зафиксировать согласие на телеметрию капчи. user_id: %s, error: %s, Host: %s",
                tostring(result), tostring(captcha_err), host))
    end

    logs:write("info",
        string.format("[main/rest/http/routers/auth/endpoints/register.lua] Пользователь зарегистрирован. username: %s, user_id: %s, Host: %s",
            tostring(body.username), tostring(result), host))

    return res:status(200):json({ok = true})
end

return register