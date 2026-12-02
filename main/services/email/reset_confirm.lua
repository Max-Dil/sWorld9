-- main/services/email/reset_confirm.lua
local postgres = require("db.postgres.postgres")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local base64 = require("libs.base64")
local uuid = require("libs.uuid")
local ticket = require("services.email.ticket")
local session_end_all = require("services.user.session.end_all")
local logs = require("luhtp.logs")

local MIN_PASSWORD_LENGTH = 8
local MAX_PASSWORD_LENGTH = 50
local HASH_ITERATIONS = 6767

local reset_confirm = function (reset_ticket, password)
    if type(reset_ticket) ~= "string" or reset_ticket == "" then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Тикет не передан. тип: %s",
                type(reset_ticket)))
        return nil, "email.ticket_invalid"
    end

    local user_id, ticket_err = ticket.resolve(reset_ticket)

    if not user_id then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Тикет не подтверждён. error: %s",
                tostring(ticket_err)))
        return nil, ticket_err
    end

    if type(password) ~= "string" then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Пароль не является строкой. user_id: %d, тип: %s",
                user_id, type(password)))
        return nil, "user.password_not_string"
    end

    if #password < MIN_PASSWORD_LENGTH then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Пароль слишком короткий. user_id: %d, длина: %d",
                user_id, #password))
        return nil, "user.password_min_length"
    end

    if #password > MAX_PASSWORD_LENGTH then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Пароль слишком длинный. user_id: %d, длина: %d",
                user_id, #password))
        return nil, "user.password_max_length"
    end

    local salt = uuid()
    local password_hash, hash_err = scram_pbkdf2(password, salt, HASH_ITERATIONS)

    if not password_hash then
        logs:write("error", string.format(
            "[services/email/reset_confirm.lua] Не удалось вычислить хеш пароля. user_id: %d, error: %s",
                user_id, tostring(hash_err)))
        return nil, "user.password_hash_failed"
    end

    password_hash = base64.encode(password_hash)

    local row, err, state = postgres:query_one([[
        UPDATE users
        SET password_hash = $2, salt = $3
        WHERE id = $1
        RETURNING id
    ]], user_id, password_hash, salt)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/email/reset_confirm.lua] Ошибка обновления пароля. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "user.password_update_failed"
        end

        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Пользователь не найден. user_id: %d", user_id))
        return nil, "user.not_found"
    end

    ticket.consume(reset_ticket)

    local ended, end_err = session_end_all(user_id)

    if not ended then
        logs:write("warning", string.format(
            "[services/email/reset_confirm.lua] Не удалось завершить сессии после сброса пароля. user_id: %d, error: %s",
                user_id, tostring(end_err)))
    end

    logs:write("info", string.format(
        "[services/email/reset_confirm.lua] Пароль изменён. user_id: %d",
            user_id))

    return true
end

return reset_confirm