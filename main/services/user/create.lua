-- main/services/user/create.lua
local logs = require("luhtp.logs")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local postgres = require("db.postgres.postgres")
local uuid = require("libs.uuid")
local base64 = require("libs.base64")

local create = function (username, password, ip)
    if type(username) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/create.lua] Никнейм не является строкой. username: %s, тип: %s",
                tostring(username), type(username)))
        return nil, "Никнейм не является строкой"
    end

    username = username:gsub("^%s*(.-)%s*$", "%1")

    if username:len() < 3 or username:len() > 20 then
        logs:write("warning", string.format(
            "[services/user/create.lua] Никнейм должен быть от 3 до 20 символов. username: %s, длина: %d",
                username, username:len()))
        return nil, "Никнейм должен быть от 3 до 20 символов"
    end

    if not username:match("^[a-zA-Z0-9_]+$") then
        logs:write("warning", string.format(
            "[services/user/create.lua] Никнейм может содержать только латинские буквы, цифры и нижнее подчеркивание. username: %s",
                username))
        return nil, "Никнейм может содержать только латинские буквы, цифры и нижнее подчеркивание"
    end

    if type(password) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/create.lua] Пароль не является строкой. password: %s, тип: %s",
                tostring(password), type(password)))
        return nil, "Пароль не является строкой"
    end

    if password:len() < 8 then
        logs:write("warning", string.format(
            "[services/user/create.lua] Пароль должен содержать минимум 8 символов. длина: %d",
                password:len()))
        return nil, "Пароль должен содержать минимум 8 символов"
    end

    if password:len() > 50 then
        logs:write("warning", string.format(
            "[services/user/create.lua] Пароль не должен превышать 50 символов. длина: %d",
                password:len()))
        return nil, "Пароль не должен превышать 50 символов"
    end

    local salt = uuid()

    local password_hash, hash_err = scram_pbkdf2(password, salt, 6767)
    if not password_hash then
        logs:write("error", string.format(
            "[services/user/create.lua] Не удалось вычислить хеш пароля. username: %s, error: %s",
                username, tostring(hash_err)))
        return nil, "Не удалось вычислить хеш пароля"
    end

    password_hash = base64.encode(password_hash)

    local row, err, state = postgres:query_one([[
        INSERT INTO users (username, password_hash, salt)
        VALUES ($1, $2, $3)
        RETURNING id, username, telegram, tg_chat_id, is_premium, created_at
    ]], username, password_hash, salt)

    if not row then
        if tostring(state) == "23505" then
            logs:write("warning", string.format(
                "[services/user/create.lua] Никнейм уже занят. username: %s",
                    username))
            return nil, "Никнейм уже занят"
        end

        logs:write("error", string.format(
            "[services/user/create.lua] Не удалось сохранить пользователя. username: %s, error: %s, sqlstate: %s",
                username, tostring(err), tostring(state)))
        return nil, "Не удалось создать пользователя"
    end

    logs:write("info", string.format(
        "[services/user/create.lua] Пользователь создан. id: %s, username: %s",
            tostring(row.id), tostring(row.username)))

    return true
end

return create