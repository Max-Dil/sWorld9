-- main/services/email/code/check.lua
local redis = require("db.redis.redis")
local cjson = require("cjson")
local safe_equal = require("libs.safe_equal")
local mask_email = require("libs.mask_email")
local code_key = require("services.email.code.key")
local code_ttl = require("services.email.code.ttl")
local code_max_attempts = require("services.email.code.max_attempts")
local code_hash = require("services.email.code.hash")
local attempts_hit = require("services.email.attempts.hit")
local attempts_clear = require("services.email.attempts.clear")
local constants = require("services.email.code.constants")
local logs = require("luhtp.logs")

local check = function (scope, identity, code)
    if type(scope) ~= "string" or scope == "" or #scope > constants.MAX_SCOPE_LENGTH
        or type(identity) ~= "string" or identity == "" or #identity > constants.MAX_IDENTITY_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/check.lua] Некорректный ключ проверки кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    if type(code) ~= "string" or code == "" or #code > constants.MAX_CODE_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/check.lua] Некорректный код. scope: %s",
                scope))
        return nil, "email.code_required"
    end

    local key = code_key(scope, identity)
    local ok, value, err = pcall(redis.command, redis, "GET", key)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/code/check.lua] Ошибка Redis при чтении кода. scope: %s, error: %s",
                scope, tostring(err or value)))
        return nil, "email.store_failed"
    end

    if not value then
        logs:write("warning",
            string.format("[main/services/email/code/check.lua] Код не найден или истёк. scope: %s",
                scope))
        return nil, "email.code_expired"
    end

    local decoded_ok, data = pcall(cjson.decode, value)

    if not decoded_ok or type(data) ~= "table" or type(data.salt) ~= "string"
        or type(data.hash) ~= "string" or type(data.email) ~= "string" then
        logs:write("error",
            string.format("[main/services/email/code/check.lua] Некорректные данные кода в хранилище. scope: %s",
                scope))
        return nil, "email.store_failed"
    end

    local count, attempts_err = attempts_hit(scope, identity, code_ttl())

    if not count then
        logs:write("error",
            string.format("[main/services/email/code/check.lua] Не удалось учесть попытку. scope: %s, error: %s",
                scope, tostring(attempts_err)))
        return nil, "email.store_failed"
    end

    if count > code_max_attempts() then
        pcall(redis.command, redis, "DEL", key)
        attempts_clear(scope, identity)
        logs:write("warning",
            string.format("[main/services/email/code/check.lua] Превышено число попыток ввода кода. scope: %s, count: %d",
                scope, count))
        return nil, "email.too_many_attempts"
    end

    local computed, hash_err = code_hash(code, data.salt)

    if not computed then
        logs:write("error",
            string.format("[main/services/email/code/check.lua] Не удалось вычислить хеш введённого кода. scope: %s, error: %s",
                scope, tostring(hash_err)))
        return nil, "email.store_failed"
    end

    if not safe_equal(computed, data.hash) then
        logs:write("warning",
            string.format("[main/services/email/code/check.lua] Неверный код. scope: %s, попытка: %d",
                scope, count))
        return nil, "email.code_invalid"
    end

    logs:write("info",
        string.format("[main/services/email/code/check.lua] Код подтверждён. scope: %s, email: %s",
            scope, mask_email(data.email)))

    return data.email
end

return check