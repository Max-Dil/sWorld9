-- main/services/user/create.lua
local logs = require("luhtp.logs")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local postgres = require("db.postgres.postgres")
local uuid = require("libs.uuid")
local base64 = require("libs.base64")
local user_constants = require("services.user.constants")
local age_check = require("services.user.age_check")

local create = function (username, password, ip, age_confirmed, captcha_telemetry)
    if type(username) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Никнейм не является строкой. username: %s, тип: %s",
                tostring(username), type(username)))
        return nil, "user.nickname_not_string"
    end

    username = username:gsub("^%s*(.-)%s*$", "%1")

    local username_len = username:len()
    if username_len < 3 or username_len > 20 then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Никнейм должен быть от 3 до 20 символов. username: %s, длина: %d",
                username, username_len))
        return nil, "user.nickname_length"
    end

    if username:lower():sub(-4) == ".bot" then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Никнейм с суффиксом .bot зарезервирован для ботов. username: %s",
                username))
        return nil, "user.nickname_bot_suffix"
    end

    if not username:match("^[a-zA-Z0-9_]+$") then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Никнейм может содержать только латинские буквы, цифры и нижнее подчеркивание. username: %s",
                username))
        return nil, "user.nickname_format"
    end

    if type(password) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Пароль не является строкой. password: %s, тип: %s",
                tostring(password), type(password)))
        return nil, "user.password_not_string"
    end

    local password_len = password:len()
    if password_len < 8 then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Пароль должен содержать минимум 8 символов. длина: %d",
                password_len))
        return nil, "user.password_min_length"
    end

    if password_len > 50 then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Пароль не должен превышать 50 символов. длина: %d",
                password_len))
        return nil, "user.password_max_length"
    end

    if captcha_telemetry ~= true then
        logs:write("warning",
            string.format("[main/services/user/create.lua] Требуется согласие на обработку телеметрии капчи. username: %s",
                username))
        return nil, "consent.telemetry_required"
    end

    local age_ok, age_err = age_check(age_confirmed, ip)
    if not age_ok then
        return nil, age_err
    end

    local salt = uuid()

    local password_hash, hash_err = scram_pbkdf2(password, salt, user_constants.HASH_ITERATIONS)
    if not password_hash then
        logs:write("error",
            string.format("[main/services/user/create.lua] Не удалось вычислить хеш пароля. username: %s, error: %s",
                username, tostring(hash_err)))
        return nil, "user.password_hash_failed"
    end

    password_hash = base64.encode(password_hash)

    local row, err, state = postgres:query_one([[
        INSERT INTO users (username, password_hash, salt)
        VALUES ($1, $2, $3)
        RETURNING id, username, telegram, tg_chat_id, is_premium, created_at
    ]], username, password_hash, salt)

    if not row then
        if tostring(state) == "23505" then
            logs:write("warning",
                string.format("[main/services/user/create.lua] Никнейм уже занят. username: %s",
                    username))
            return nil, "user.nickname_taken"
        end

        logs:write("error",
            string.format("[main/services/user/create.lua] Не удалось сохранить пользователя. username: %s, error: %s, sqlstate: %s",
                username, tostring(err), tostring(state)))
        return nil, "user.create_failed"
    end

    logs:write("info",
        string.format("[main/services/user/create.lua] Пользователь создан. id: %s, username: %s",
            tostring(row.id), tostring(row.username)))

    return tonumber(row.id)
end

return create