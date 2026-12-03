-- main/services/email/attempts/hit.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local constants = require("services.email.attempts.constants")
local build_key = require("services.email.attempts.key")

local hit = function (scope, identity, ttl)
    local key = build_key(scope, identity)

    if not key then
        return nil, "email.store_failed"
    end

    if type(ttl) ~= "number" or ttl % 1 ~= 0 or ttl < 1 then
        logs:write("warning",
            string.format("[main/services/email/attempts/hit.lua] Некорректный ttl попыток. scope: %s, ttl: %s",
                scope, tostring(ttl)))
        return nil, "email.store_failed"
    end

    local ok, count, err = pcall(redis.command, redis,
        "EVAL",
        constants.HIT_SCRIPT,
        1,
        key,
        ttl)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/attempts/hit.lua] Ошибка Redis при учёте попыток. scope: %s, error: %s",
                scope, tostring(err or count)))
        return nil, "email.store_failed"
    end

    count = tonumber(count)

    if not count then
        logs:write("error",
            string.format("[main/services/email/attempts/hit.lua] Redis вернул не число. scope: %s",
                scope))
        return nil, "email.store_failed"
    end

    return count
end

return hit