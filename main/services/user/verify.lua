-- main/services/user/verify.lua
local logs = require("luhtp.logs")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local base64 = require("libs.base64")
local bit = require("bit")
local postgres = require("db.postgres.postgres")

local safe_equal = function (a, b)
    if type(a) ~= "string" or type(b) ~= "string" then
        return false
    end

    if #a ~= #b then
        return false
    end

    local diff = 0
    for i = 1, #a do
        diff = bit.bor(diff, bit.bxor(a:byte(i), b:byte(i)))
    end

    return diff == 0
end

local verify = function (user_id, password)
    if type(user_id) ~= "number" then
        -- здесь user_id может быть чем угодно, поэтому оставляем tostring/%s
        logs:write("warning", string.format(
            "[services/user/verify.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    if type(password) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/verify.lua] Пароль не является строкой. user_id: %d, тип: %s",
                user_id, type(password)))
        return nil, "Пароль не является строкой"
    end

    if password:len() == 0 then
        logs:write("warning", string.format(
            "[services/user/verify.lua] Пустой пароль. user_id: %d",
                user_id))
        return false, "Неверный логин или пароль"
    end

    local row, err, state = postgres:query_one([[
        SELECT password_hash, salt FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/user/verify.lua] Ошибка запроса пользователя. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "Не удалось проверить пароль"
        end

        logs:write("warning", string.format(
            "[services/user/verify.lua] Пользователь не найден. user_id: %d",
                user_id))
        return false, "Неверный логин или пароль"
    end

    local stored_hash = row.password_hash
    local salt = row.salt

    if type(stored_hash) ~= "string" or type(salt) ~= "string"
        or stored_hash:len() == 0 or salt:len() == 0 then
        logs:write("error", string.format(
            "[services/user/verify.lua] Некорректные данные пользователя. user_id: %d",
                user_id))
        return nil, "Некорректные данные пользователя"
    end

    local computed, hash_err = scram_pbkdf2(password, salt, 6767)
    if not computed then
        logs:write("error", string.format(
            "[services/user/verify.lua] Не удалось вычислить хеш пароля. user_id: %d, error: %s",
                user_id, tostring(hash_err)))
        return nil, "Не удалось вычислить хеш пароля"
    end

    computed = base64.encode(computed)

    if not safe_equal(computed, stored_hash) then
        logs:write("info", string.format(
            "[services/user/verify.lua] Неверный пароль. user_id: %d",
                user_id))
        return false, "Неверный логин или пароль"
    end

    logs:write("info", string.format(
        "[services/user/verify.lua] Пароль верный. user_id: %d",
            user_id))

    return true, nil
end

return verify