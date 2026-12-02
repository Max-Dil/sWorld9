-- main/services/email/attempts.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")

local KEY_PREFIX = "email:attempt:"
local MAX_SCOPE_LENGTH = 32
local MAX_IDENTITY_LENGTH = 128

local HIT_SCRIPT = [[
    local count = redis.call('INCR', KEYS[1])
    if count == 1 then
        redis.call('EXPIRE', KEYS[1], ARGV[1])
    end
    return count
]]

local build_key = function (scope, identity)
    return KEY_PREFIX .. scope .. ":" .. identity
end

local valid_key = function (scope, identity)
    return type(scope) == "string" and scope ~= "" and #scope <= MAX_SCOPE_LENGTH
        and type(identity) == "string" and identity ~= "" and #identity <= MAX_IDENTITY_LENGTH
end

local hit = function (scope, identity, ttl)
    if not valid_key(scope, identity) then
        logs:write("warning", string.format(
            "[services/email/attempts.lua] Некорректный ключ попыток. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    if type(ttl) ~= "number" or ttl % 1 ~= 0 or ttl < 1 then
        logs:write("warning", string.format(
            "[services/email/attempts.lua] Некорректный ttl попыток. scope: %s, ttl: %s",
                scope, tostring(ttl)))
        return nil, "email.store_failed"
    end

    local ok, count, err = pcall(redis.command, redis,
        "EVAL",
        HIT_SCRIPT,
        1,
        build_key(scope, identity),
        ttl)

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/attempts.lua] Ошибка Redis при учёте попыток. scope: %s, error: %s",
                scope, tostring(err or count)))
        return nil, "email.store_failed"
    end

    count = tonumber(count)

    if not count then
        logs:write("error", string.format(
            "[services/email/attempts.lua] Redis вернул не число. scope: %s", scope))
        return nil, "email.store_failed"
    end

    return count
end

local clear = function (scope, identity)
    if not valid_key(scope, identity) then
        logs:write("warning", string.format(
            "[services/email/attempts.lua] Некорректный ключ попыток. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", build_key(scope, identity))

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/attempts.lua] Ошибка Redis при сбросе попыток. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    return true
end

local exports = {}

exports.hit = hit
exports.clear = clear

return exports