-- main/services/email/reset_verify/reset_verify.lua
local code_check = require("services.email.code.check")
local code_consume = require("services.email.code.consume")
local ticket_issue = require("services.email.ticket.issue")
local user_get_id = require("services.user.get_id")
local logs = require("luhtp.logs")
local normalize = require("services.email.reset_verify.normalize")

local reset_verify = function (identifier, code, host)
    local nickname, normalized_code = normalize(identifier, code)

    if not nickname then
        logs:write("warning",
            string.format("[main/services/email/reset_verify/reset_verify.lua] Некорректные данные проверки. Host: %s",
                tostring(host)))
        return nil, "email.code_invalid"
    end

    local user_id, id_err = user_get_id(nickname)

    if not user_id then
        if id_err ~= "user.not_found" then
            logs:write("error",
                string.format("[main/services/email/reset_verify/reset_verify.lua] Ошибка поиска аккаунта. error: %s, Host: %s",
                    tostring(id_err), tostring(host)))
        end

        return nil, "email.code_invalid"
    end

    local email, check_err = code_check("reset", tostring(user_id), normalized_code)

    if not email then
        logs:write("warning",
            string.format("[main/services/email/reset_verify/reset_verify.lua] Код сброса не подтверждён. user_id: %d, error: %s",
                user_id, tostring(check_err)))
        return nil, check_err or "email.code_invalid"
    end

    local reset_ticket, ticket_err = ticket_issue(user_id)

    if not reset_ticket then
        logs:write("error",
            string.format("[main/services/email/reset_verify/reset_verify.lua] Не удалось выдать тикет сброса. user_id: %d, error: %s",
                user_id, tostring(ticket_err)))
        return nil, ticket_err
    end

    code_consume("reset", tostring(user_id))

    logs:write("info",
        string.format("[main/services/email/reset_verify/reset_verify.lua] Код сброса подтверждён. user_id: %d",
            user_id))

    return reset_ticket
end

return reset_verify