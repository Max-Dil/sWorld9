-- main/services/email/attempts/clear.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local build_key = require("services.email.attempts.key")

local clear = function (scope, identity)
    local key = build_key(scope, identity)

    if not key then
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", key)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/attempts/clear.lua] Ошибка Redis при сбросе попыток. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    return true
end

return clear