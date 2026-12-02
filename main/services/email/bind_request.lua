-- main/services/email/bind_request.lua
local config = require("libs.config")
local validate_email = require("libs.validate_email")
local mask_email = require("libs.mask_email")
local rate_limit = require("services.email.rate_limit")
local code_store = require("services.email.code")
local mail_send = require("services.email.send")
local logs = require("luhtp.logs")

local DEFAULT_LIMIT = 3
local LIMIT_TTL = 3600
local CODE_LENGTH = 6

local get_limit = function ()
    local limit = config.get_number("EMAIL_BIND_LIMIT_PER_HOUR")

    if not limit or limit < 1 then
        return DEFAULT_LIMIT
    end

    return math.floor(limit)
end

local bind_request = function (user_id, email)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning", string.format(
            "[services/email/bind_request.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local normalized, email_err = validate_email(email)

    if not normalized then
        logs:write("warning", string.format(
            "[services/email/bind_request.lua] Некорректная почта. user_id: %d, error: %s",
                user_id, tostring(email_err)))
        return nil, email_err
    end

    local allowed, limit_err = rate_limit("bind", tostring(user_id), get_limit(), LIMIT_TTL,
        "email.bind_limit")

    if not allowed then
        logs:write("warning", string.format(
            "[services/email/bind_request.lua] Лимит привязки почты не пройден. user_id: %d, error: %s",
                user_id, tostring(limit_err)))
        return nil, limit_err
    end

    local code, code_err = code_store.issue("bind", tostring(user_id), normalized, CODE_LENGTH,
        "digits")

    if not code then
        logs:write("error", string.format(
            "[services/email/bind_request.lua] Не удалось выдать код. user_id: %d, error: %s",
                user_id, tostring(code_err)))
        return nil, code_err
    end

    local sent, send_err = mail_send(normalized, "Привязка почты sWorld",
        string.format(
            "Код подтверждения привязки почты: %s\n\nКод действует 15 минут. Если вы не запрашивали привязку, просто проигнорируйте письмо.",
            code))

    if not sent then
        code_store.consume("bind", tostring(user_id))
        logs:write("error", string.format(
            "[services/email/bind_request.lua] Письмо не отправлено. user_id: %d, email: %s, error: %s",
                user_id, mask_email(normalized), tostring(send_err)))
        return nil, send_err
    end

    logs:write("info", string.format(
        "[services/email/bind_request.lua] Код привязки отправлен. user_id: %d, email: %s",
            user_id, mask_email(normalized)))

    return true
end

return bind_request