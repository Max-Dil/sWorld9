-- main/services/email/rate_limit.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")

local KEY_PREFIX = "email:limit:"
local MAX_SCOPE_LENGTH = 32
local MAX_IDENTITY_LENGTH = 128

local LIMIT_SCRIPT = [[
    local count = redis.call('INCR', KEYS[1])
    if count == 1 then
        redis.call('EXPIRE', KEYS[1], ARGV[1])
    end
    return count
]]

local check = function (scope, identity, limit, ttl, code)
    if type(scope) ~= "string" or scope == "" or #scope > MAX_SCOPE_LENGTH then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Некорректный скоуп лимита. scope: %s",
                tostring(scope)))
        return nil, "common.limit_scope_invalid"
    end

    if type(identity) ~= "string" or identity == "" or #identity > MAX_IDENTITY_LENGTH then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Некорректный идентификатор лимита. scope: %s, identity: %s",
                scope, tostring(identity)))
        return nil, "common.limit_identity_invalid"
    end

    if type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Некорректный лимит. scope: %s, limit: %s",
                scope, tostring(limit)))
        return nil, "common.limit_invalid"
    end

    if type(ttl) ~= "number" or ttl % 1 ~= 0 or ttl < 1 then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Некорректный ttl лимита. scope: %s, ttl: %s",
                scope, tostring(ttl)))
        return nil, "common.limit_invalid"
    end

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Некорректный код ошибки лимита. scope: %s",
                scope))
        return nil, "common.limit_invalid"
    end

    local ok, count, err = pcall(redis.command, redis,
        "EVAL",
        LIMIT_SCRIPT,
        1,
        KEY_PREFIX .. scope .. ":" .. identity,
        ttl)

    if not ok then
        logs:write("error", string.format(
            "[services/email/rate_limit.lua] Ошибка Redis при проверке лимита. scope: %s, error: %s",
                scope, tostring(count)))
        return nil, "common.redis_error"
    end

    if err then
        logs:write("error", string.format(
            "[services/email/rate_limit.lua] Ошибка Redis при проверке лимита. scope: %s, error: %s",
                scope, tostring(err)))
        return nil, "common.redis_error"
    end

    count = tonumber(count)

    if not count then
        logs:write("error", string.format(
            "[services/email/rate_limit.lua] Redis вернул не число. scope: %s", scope))
        return nil, "common.redis_error"
    end

    if count > limit then
        logs:write("warning", string.format(
            "[services/email/rate_limit.lua] Превышен лимит. scope: %s, count: %d, limit: %d",
                scope, count, limit))
        return nil, code
    end

    logs:write("info", string.format(
        "[services/email/rate_limit.lua] Лимит пройден. scope: %s, count: %d, limit: %d",
            scope, count, limit))

    return true
end

return check