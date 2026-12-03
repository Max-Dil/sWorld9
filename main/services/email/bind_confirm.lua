-- main/services/email/bind_confirm.lua
local code_check = require("services.email.code.check")
local code_consume = require("services.email.code.consume")
local user_set_email = require("services.user.set_email")
local logs = require("luhtp.logs")

local MAX_CODE_LENGTH = 8

local bind_confirm = function (user_id, code)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[main/services/email/bind_confirm.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if type(code) ~= "string" then
        logs:write("warning",
            string.format("[main/services/email/bind_confirm.lua] Код не является строкой. user_id: %d, тип: %s",
                user_id, type(code)))
        return nil, "email.code_required"
    end

    code = code:gsub("%s", "")

    if code == "" or #code > MAX_CODE_LENGTH or not code:match("^%d+$") then
        logs:write("warning",
            string.format("[main/services/email/bind_confirm.lua] Некорректный код. user_id: %d",
                user_id))
        return nil, "email.code_invalid"
    end

    local email, check_err = code_check("bind", tostring(user_id), code)

    if not email then
        logs:write("warning",
            string.format("[main/services/email/bind_confirm.lua] Код не подтверждён. user_id: %d, error: %s",
                user_id, tostring(check_err)))
        return nil, check_err
    end

    local row, set_err = user_set_email(user_id, email)

    if not row then
        logs:write("warning",
            string.format("[main/services/email/bind_confirm.lua] Не удалось сохранить почту. user_id: %d, error: %s",
                user_id, tostring(set_err)))
        return nil, set_err
    end

    code_consume("bind", tostring(user_id))

    logs:write("info",
        string.format("[main/services/email/bind_confirm.lua] Почта привязана. user_id: %d",
            user_id))

    return row
end

return bind_confirm