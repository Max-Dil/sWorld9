-- main/services/email/bind_request/bind_request.lua
local validate_email = require("libs.validate_email")
local mask_email = require("libs.mask_email")
local rate_limit = require("services.email.rate_limit")
local code_issue = require("services.email.code.issue")
local code_consume = require("services.email.code.consume")
local mail_send = require("services.email.send.send")
local logs = require("luhtp.logs")
local constants = require("services.email.bind_request.constants")
local get_limit = require("services.email.bind_request.get_limit")

local bind_request = function (user_id, email)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[main/services/email/bind_request/bind_request.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local normalized, email_err = validate_email(email)

    if not normalized then
        logs:write("warning",
            string.format("[main/services/email/bind_request/bind_request.lua] Некорректная почта. user_id: %d, error: %s",
                user_id, tostring(email_err)))
        return nil, email_err
    end

    local allowed, limit_err = rate_limit("bind", tostring(user_id), get_limit(), constants.LIMIT_TTL,
        "email.bind_limit")

    if not allowed then
        logs:write("warning",
            string.format("[main/services/email/bind_request/bind_request.lua] Лимит привязки почты не пройден. user_id: %d, error: %s",
                user_id, tostring(limit_err)))
        return nil, limit_err
    end

    local code, code_err = code_issue("bind", tostring(user_id), normalized, constants.CODE_LENGTH,
        "digits")

    if not code then
        logs:write("error",
            string.format("[main/services/email/bind_request/bind_request.lua] Не удалось выдать код. user_id: %d, error: %s",
                user_id, tostring(code_err)))
        return nil, code_err
    end

    local sent, send_err = mail_send(normalized, "Привязка почты sWorld",
        string.format(
            "Код подтверждения привязки почты: %s\n\nКод действует 15 минут. Если вы не запрашивали привязку, просто проигнорируйте письмо.",
            code))

    if not sent then
        code_consume("bind", tostring(user_id))
        logs:write("error",
            string.format("[main/services/email/bind_request/bind_request.lua] Письмо не отправлено. user_id: %d, email: %s, error: %s",
                user_id, mask_email(normalized), tostring(send_err)))
        return nil, send_err
    end

    logs:write("info",
        string.format("[main/services/email/bind_request/bind_request.lua] Код привязки отправлен. user_id: %d, email: %s",
            user_id, mask_email(normalized)))

    return true
end

return bind_request