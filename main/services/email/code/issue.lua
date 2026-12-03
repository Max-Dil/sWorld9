-- main/services/email/code/issue.lua
local redis = require("db.redis.redis")
local cjson = require("cjson")
local random_code = require("libs.random_code")
local uuid = require("libs.uuid")
local mask_email = require("libs.mask_email")
local code_key = require("services.email.code.key")
local code_ttl = require("services.email.code.ttl")
local code_hash = require("services.email.code.hash")
local attempts_clear = require("services.email.attempts.clear")
local constants = require("services.email.code.constants")
local logs = require("luhtp.logs")

local issue = function (scope, identity, email, length, alphabet)
    if type(scope) ~= "string" or scope == "" or #scope > constants.MAX_SCOPE_LENGTH
        or type(identity) ~= "string" or identity == "" or #identity > constants.MAX_IDENTITY_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/issue.lua] Некорректный ключ выдачи кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    if type(email) ~= "string" or email == "" or #email > constants.MAX_EMAIL_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/issue.lua] Некорректная почта. scope: %s",
                scope))
        return nil, "email.recipient_invalid"
    end

    if type(length) ~= "number" or length % 1 ~= 0 or length < constants.MIN_CODE_LENGTH
        or length > constants.MAX_CODE_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/issue.lua] Некорректная длина кода. scope: %s, length: %s",
                scope, tostring(length)))
        return nil, "email.store_failed"
    end

    if alphabet ~= "digits" and alphabet ~= "token" then
        logs:write("warning",
            string.format("[main/services/email/code/issue.lua] Некорректный алфавит кода. scope: %s, alphabet: %s",
                scope, tostring(alphabet)))
        return nil, "email.store_failed"
    end

    local code

    if alphabet == "digits" then
        code = random_code.digits(length)
    else
        code = random_code.token(length)
    end

    if not code then
        logs:write("error",
            string.format("[main/services/email/code/issue.lua] Не удалось сгенерировать код. scope: %s",
                scope))
        return nil, "email.store_failed"
    end

    local salt = uuid()
    local hash, hash_err = code_hash(code, salt)

    if not hash then
        logs:write("error",
            string.format("[main/services/email/code/issue.lua] Не удалось вычислить хеш кода. scope: %s, error: %s",
                scope, tostring(hash_err)))
        return nil, "email.store_failed"
    end

    local payload, encode_err = cjson.encode({
        email = email,
        salt = salt,
        hash = hash
    })

    if not payload then
        logs:write("error",
            string.format("[main/services/email/code/issue.lua] Ошибка кодирования кода. scope: %s, error: %s",
                scope, tostring(encode_err)))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis,
        "SETEX",
        code_key(scope, identity),
        code_ttl(),
        payload)

    if not ok or err or not result then
        logs:write("error",
            string.format("[main/services/email/code/issue.lua] Ошибка Redis при сохранении кода. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    attempts_clear(scope, identity)

    logs:write("info",
        string.format("[main/services/email/code/issue.lua] Код выдан. scope: %s, email: %s",
            scope, mask_email(email)))

    return code
end

return issue