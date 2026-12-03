-- main/services/email/send/send.lua
local httpc = require("httpc")
local cjson = require("cjson")
local mask_email = require("libs.mask_email")
local logs = require("luhtp.logs")
local constants = require("services.email.send.constants")
local get_url = require("services.email.send.get_url")
local get_timeout = require("services.email.send.get_timeout")

local send = function (recipient, subject, message)
    if type(recipient) ~= "string" or recipient == "" or #recipient > constants.MAX_RECIPIENT_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/send/send.lua] Некорректный получатель. recipient: %s",
                tostring(recipient)))
        return nil, "email.recipient_invalid"
    end

    if type(subject) ~= "string" or subject == "" or #subject > constants.MAX_SUBJECT_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/send/send.lua] Некорректная тема письма. recipient: %s",
                mask_email(recipient)))
        return nil, "email.subject_invalid"
    end

    if type(message) ~= "string" or message == "" or #message > constants.MAX_MESSAGE_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/send/send.lua] Некорректное тело письма. recipient: %s",
                mask_email(recipient)))
        return nil, "email.message_invalid"
    end

    local url = get_url()

    if not url then
        logs:write("error", "[main/services/email/send/send.lua] Не задан EMAIL_URL, отправка письма невозможна")
        return nil, "email.not_configured"
    end

    local body, encode_err = cjson.encode({
        recipient_email = recipient,
        subject = subject,
        message = message
    })

    if not body then
        logs:write("error",
            string.format("[main/services/email/send/send.lua] Ошибка кодирования запроса. recipient: %s, error: %s",
                mask_email(recipient), tostring(encode_err)))
        return nil, "email.send_failed"
    end

    local response, err = httpc.request({
        url = url .. "/api/send",
        method = "POST",
        headers = {["Content-Type"] = "application/json"},
        body = body,
        timeout_ms = get_timeout(),
        max_body_bytes = constants.MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error",
            string.format("[main/services/email/send/send.lua] Сервис почты недоступен. recipient: %s, error: %s",
                mask_email(recipient), tostring(err)))
        return nil, "email.send_failed"
    end

    if response.status ~= 200 then
        logs:write("error",
            string.format("[main/services/email/send/send.lua] Сервис почты вернул ошибку. recipient: %s, status: %s",
                mask_email(recipient), tostring(response.status)))
        return nil, "email.send_failed"
    end

    logs:write("info",
        string.format("[main/services/email/send/send.lua] Письмо отправлено. recipient: %s",
            mask_email(recipient)))

    return true
end

return send