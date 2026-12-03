-- main/services/email/reset_request/reset_request.lua
local mask_email = require("libs.mask_email")
local rate_limit = require("services.email.rate_limit")
local code_issue = require("services.email.code.issue")
local code_consume = require("services.email.code.consume")
local mail_send = require("services.email.send.send")
local user_get_id = require("services.user.get_id")
local user_get_email = require("services.user.get_email")
local logs = require("luhtp.logs")
local constants = require("services.email.reset_request.constants")
local get_limit = require("services.email.reset_request.get_limit")

local reset_request = function (identifier, host)
    if type(identifier) ~= "string" then
        logs:write("warning",
            string.format("[main/services/email/reset_request/reset_request.lua] Идентификатор не является строкой. тип: %s, Host: %s",
                type(identifier), tostring(host)))
        return nil, "auth.login_password_required"
    end

    identifier = identifier:gsub("^%s*(.-)%s*$", "%1")

    if identifier == "" or #identifier > 64 then
        logs:write("warning",
            string.format("[main/services/email/reset_request/reset_request.lua] Некорректный идентификатор. Host: %s",
                tostring(host)))
        return nil, "auth.login_password_required"
    end

    local allowed, limit_err = rate_limit("reset", tostring(host), get_limit(), constants.LIMIT_TTL,
        "auth.reset_limit")

    if not allowed then
        logs:write("warning",
            string.format("[main/services/email/reset_request/reset_request.lua] Лимит запросов сброса не пройден. Host: %s, error: %s",
                tostring(host), tostring(limit_err)))
        return nil, limit_err
    end

    local user_id, id_err = user_get_id(identifier)

    if not user_id then
        if id_err == "user.not_found" then
            logs:write("info",
                string.format("[main/services/email/reset_request/reset_request.lua] Аккаунт не найден, ответ нейтральный. Host: %s",
                    tostring(host)))
            return true
        end

        logs:write("error",
            string.format("[main/services/email/reset_request/reset_request.lua] Ошибка поиска аккаунта. error: %s, Host: %s",
                tostring(id_err), tostring(host)))
        return true
    end

    local email, email_err = user_get_email(user_id)

    if email_err then
        logs:write("error",
            string.format("[main/services/email/reset_request/reset_request.lua] Ошибка получения почты. user_id: %d, error: %s, Host: %s",
                user_id, tostring(email_err), tostring(host)))
        return true
    end

    if type(email) ~= "string" or email == "" then
        logs:write("info",
            string.format("[main/services/email/reset_request/reset_request.lua] У аккаунта нет почты, ответ нейтральный. user_id: %d, Host: %s",
                user_id, tostring(host)))
        return true
    end

    local code, code_err = code_issue("reset", tostring(user_id), email, constants.CODE_LENGTH,
        "token")

    if not code then
        logs:write("error",
            string.format("[main/services/email/reset_request/reset_request.lua] Не удалось выдать код сброса. user_id: %d, error: %s",
                user_id, tostring(code_err)))
        return true
    end

    local sent, send_err = mail_send(email, "Сброс пароля sWorld",
        string.format(
            "Код для сброса пароля: %s\n\nКод действует 15 минут. Если вы не запрашивали сброс, просто проигнорируйте письмо.",
            code))

    if not sent then
        code_consume("reset", tostring(user_id))
        logs:write("error",
            string.format("[main/services/email/reset_request/reset_request.lua] Письмо сброса не отправлено. user_id: %d, email: %s, error: %s",
                user_id, mask_email(email), tostring(send_err)))
    end

    return true
end

return reset_request