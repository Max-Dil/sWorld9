-- main/services/email/code.lua
local redis = require("db.redis.redis")
local cjson = require("cjson")
local config = require("libs.config")
local random_code = require("libs.random_code")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local base64 = require("libs.base64")
local safe_equal = require("libs.safe_equal")
local uuid = require("libs.uuid")
local mask_email = require("libs.mask_email")
local attempts = require("services.email.attempts")
local logs = require("luhtp.logs")

local KEY_PREFIX = "email:code:"
local MAX_SCOPE_LENGTH = 32
local MAX_IDENTITY_LENGTH = 128
local DEFAULT_TTL = 900
local DEFAULT_MAX_ATTEMPTS = 5
local HASH_ITERATIONS = 6767

local get_ttl = function ()
    local ttl = config.get_number("EMAIL_CODE_TTL_SECONDS")

    if not ttl or ttl < 60 then
        return DEFAULT_TTL
    end

    return math.floor(ttl)
end

local get_max_attempts = function ()
    local max_attempts = config.get_number("EMAIL_MAX_CODE_ATTEMPTS")

    if not max_attempts or max_attempts < 1 then
        return DEFAULT_MAX_ATTEMPTS
    end

    return math.floor(max_attempts)
end

local build_key = function (scope, identity)
    return KEY_PREFIX .. scope .. ":" .. identity
end

local valid_key = function (scope, identity)
    return type(scope) == "string" and scope ~= "" and #scope <= MAX_SCOPE_LENGTH
        and type(identity) == "string" and identity ~= "" and #identity <= MAX_IDENTITY_LENGTH
end

local hash_code = function (code, salt)
    local hash, err = scram_pbkdf2(code, salt, HASH_ITERATIONS)

    if not hash then
        return nil, err
    end

    return base64.encode(hash)
end

local issue = function (scope, identity, email, length, alphabet)
    if not valid_key(scope, identity) then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректный ключ выдачи кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    if type(email) ~= "string" or email == "" or #email > 254 then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректная почта. scope: %s", scope))
        return nil, "email.recipient_invalid"
    end

    if type(length) ~= "number" or length % 1 ~= 0 or length < 4 or length > 32 then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректная длина кода. scope: %s, length: %s",
                scope, tostring(length)))
        return nil, "email.store_failed"
    end

    if alphabet ~= "digits" and alphabet ~= "token" then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректный алфавит кода. scope: %s, alphabet: %s",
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
        logs:write("error", string.format(
            "[services/email/code.lua] Не удалось сгенерировать код. scope: %s",
                scope))
        return nil, "email.store_failed"
    end

    local salt = uuid()
    local hash, hash_err = hash_code(code, salt)

    if not hash then
        logs:write("error", string.format(
            "[services/email/code.lua] Не удалось вычислить хеш кода. scope: %s, error: %s",
                scope, tostring(hash_err)))
        return nil, "email.store_failed"
    end

    local payload, encode_err = cjson.encode({
        email = email,
        salt = salt,
        hash = hash
    })

    if not payload then
        logs:write("error", string.format(
            "[services/email/code.lua] Ошибка кодирования кода. scope: %s, error: %s",
                scope, tostring(encode_err)))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis,
        "SETEX",
        build_key(scope, identity),
        get_ttl(),
        payload)

    if not ok or err or not result then
        logs:write("error", string.format(
            "[services/email/code.lua] Ошибка Redis при сохранении кода. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    attempts.clear(scope, identity)

    logs:write("info", string.format(
        "[services/email/code.lua] Код выдан. scope: %s, email: %s",
            scope, mask_email(email)))

    return code
end

local check = function (scope, identity, code)
    if not valid_key(scope, identity) then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректный ключ проверки кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    if type(code) ~= "string" or code == "" or #code > 32 then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректный код. scope: %s", scope))
        return nil, "email.code_required"
    end

    local ok, value, err = pcall(redis.command, redis, "GET", build_key(scope, identity))

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/code.lua] Ошибка Redis при чтении кода. scope: %s, error: %s",
                scope, tostring(err or value)))
        return nil, "email.store_failed"
    end

    if not value then
        logs:write("warning", string.format(
            "[services/email/code.lua] Код не найден или истёк. scope: %s", scope))
        return nil, "email.code_expired"
    end

    local decoded_ok, data = pcall(cjson.decode, value)

    if not decoded_ok or type(data) ~= "table" or type(data.salt) ~= "string"
        or type(data.hash) ~= "string" or type(data.email) ~= "string" then
        logs:write("error", string.format(
            "[services/email/code.lua] Некорректные данные кода в хранилище. scope: %s", scope))
        return nil, "email.store_failed"
    end

    local count, attempts_err = attempts.hit(scope, identity, get_ttl())

    if not count then
        logs:write("error", string.format(
            "[services/email/code.lua] Не удалось учесть попытку. scope: %s, error: %s",
                scope, tostring(attempts_err)))
        return nil, "email.store_failed"
    end

    if count > get_max_attempts() then
        pcall(redis.command, redis, "DEL", build_key(scope, identity))
        attempts.clear(scope, identity)
        logs:write("warning", string.format(
            "[services/email/code.lua] Превышено число попыток ввода кода. scope: %s, count: %d",
                scope, count))
        return nil, "email.too_many_attempts"
    end

    local computed, hash_err = hash_code(code, data.salt)

    if not computed then
        logs:write("error", string.format(
            "[services/email/code.lua] Не удалось вычислить хеш введённого кода. scope: %s, error: %s",
                scope, tostring(hash_err)))
        return nil, "email.store_failed"
    end

    if not safe_equal(computed, data.hash) then
        logs:write("warning", string.format(
            "[services/email/code.lua] Неверный код. scope: %s, попытка: %d", scope, count))
        return nil, "email.code_invalid"
    end

    logs:write("info", string.format(
        "[services/email/code.lua] Код подтверждён. scope: %s, email: %s",
            scope, mask_email(data.email)))

    return data.email
end

local consume = function (scope, identity)
    if not valid_key(scope, identity) then
        logs:write("warning", string.format(
            "[services/email/code.lua] Некорректный ключ удаления кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", build_key(scope, identity))

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/code.lua] Ошибка Redis при удалении кода. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    attempts.clear(scope, identity)

    return true
end

local exports = {}

exports.issue = issue
exports.check = check
exports.consume = consume

return exports