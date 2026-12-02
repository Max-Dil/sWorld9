-- main/services/email/reset_verify.lua
local code_store = require("services.email.code")
local ticket = require("services.email.ticket")
local user_get_id = require("services.user.get_id")
local logs = require("luhtp.logs")

local CODE_LENGTH = 12

local normalize = function (identifier, code)
    if type(identifier) ~= "string" or type(code) ~= "string" then
        return nil, nil
    end

    identifier = identifier:gsub("^%s*(.-)%s*$", "%1")
    code = code:gsub("%s", "")

    if identifier == "" or #identifier > 64 then
        return nil, nil
    end

    if #code ~= CODE_LENGTH or not code:match("^[%w]+$") then
        return nil, nil
    end

    return identifier, code:upper()
end

local reset_verify = function (identifier, code, host)
    local nickname, normalized_code = normalize(identifier, code)

    if not nickname then
        logs:write("warning", string.format(
            "[services/email/reset_verify.lua] Некорректные данные проверки. Host: %s",
                tostring(host)))
        return nil, "email.code_invalid"
    end

    local user_id, id_err = user_get_id(nickname)

    if not user_id then
        if id_err ~= "user.not_found" then
            logs:write("error", string.format(
                "[services/email/reset_verify.lua] Ошибка поиска аккаунта. error: %s, Host: %s",
                    tostring(id_err), tostring(host)))
        end

        return nil, "email.code_invalid"
    end

    local email, check_err = code_store.check("reset", tostring(user_id), normalized_code)

    if not email then
        logs:write("warning", string.format(
            "[services/email/reset_verify.lua] Код сброса не подтверждён. user_id: %d, error: %s",
                user_id, tostring(check_err)))
        return nil, check_err or "email.code_invalid"
    end

    local reset_ticket, ticket_err = ticket.issue(user_id)

    if not reset_ticket then
        logs:write("error", string.format(
            "[services/email/reset_verify.lua] Не удалось выдать тикет сброса. user_id: %d, error: %s",
                user_id, tostring(ticket_err)))
        return nil, ticket_err
    end

    code_store.consume("reset", tostring(user_id))

    logs:write("info", string.format(
        "[services/email/reset_verify.lua] Код сброса подтверждён. user_id: %d",
            user_id))

    return reset_ticket
end

return reset_verify