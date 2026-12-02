-- main/services/email/send.lua
local httpc = require("httpc")
local cjson = require("cjson")
local config = require("libs.config")
local mask_email = require("libs.mask_email")
local logs = require("luhtp.logs")

local DEFAULT_TIMEOUT_MS = 5000
local MAX_RECIPIENT_LENGTH = 254
local MAX_SUBJECT_LENGTH = 200
local MAX_MESSAGE_LENGTH = 4000
local MAX_RESPONSE_BYTES = 8192

local get_url = function ()
    local url = config.get("EMAIL_URL")

    if type(url) ~= "string" or url == "" then
        return nil
    end

    return url
end

local get_timeout = function ()
    local timeout_ms = config.get_number("EMAIL_TIMEOUT_MS")

    if not timeout_ms or timeout_ms < 1 then
        return DEFAULT_TIMEOUT_MS
    end

    return timeout_ms
end

local send = function (recipient, subject, message)
    if type(recipient) ~= "string" or recipient == "" or #recipient > MAX_RECIPIENT_LENGTH then
        logs:write("warning", string.format(
            "[services/email/send.lua] Некорректный получатель. recipient: %s",
                tostring(recipient)))
        return nil, "email.recipient_invalid"
    end

    if type(subject) ~= "string" or subject == "" or #subject > MAX_SUBJECT_LENGTH then
        logs:write("warning", string.format(
            "[services/email/send.lua] Некорректная тема письма. recipient: %s",
                mask_email(recipient)))
        return nil, "email.subject_invalid"
    end

    if type(message) ~= "string" or message == "" or #message > MAX_MESSAGE_LENGTH then
        logs:write("warning", string.format(
            "[services/email/send.lua] Некорректное тело письма. recipient: %s",
                mask_email(recipient)))
        return nil, "email.message_invalid"
    end

    local url = get_url()

    if not url then
        logs:write("error",
            "[services/email/send.lua] Не задан EMAIL_URL, отправка письма невозможна")
        return nil, "email.not_configured"
    end

    local body, encode_err = cjson.encode({
        recipient_email = recipient,
        subject = subject,
        message = message
    })

    if not body then
        logs:write("error", string.format(
            "[services/email/send.lua] Ошибка кодирования запроса. recipient: %s, error: %s",
                mask_email(recipient), tostring(encode_err)))
        return nil, "email.send_failed"
    end

    local response, err = httpc.request({
        url = url .. "/api/send",
        method = "POST",
        headers = {["Content-Type"] = "application/json"},
        body = body,
        timeout_ms = get_timeout(),
        max_body_bytes = MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error", string.format(
            "[services/email/send.lua] Сервис почты недоступен. recipient: %s, error: %s",
                mask_email(recipient), tostring(err)))
        return nil, "email.send_failed"
    end

    if response.status ~= 200 then
        logs:write("error", string.format(
            "[services/email/send.lua] Сервис почты вернул ошибку. recipient: %s, status: %s",
                mask_email(recipient), tostring(response.status)))
        return nil, "email.send_failed"
    end

    logs:write("info", string.format(
        "[services/email/send.lua] Письмо отправлено. recipient: %s",
            mask_email(recipient)))

    return true
end

return send