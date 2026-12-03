-- main/services/user/guest_limit.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local logs = require("luhtp.logs")

local LIMIT = config.get_number("GUEST_LIMIT_PER_HOUR") or 10
local TTL = 3600
local KEY_PREFIX = "guest:limit:"

local LIMIT_SCRIPT = [[
    local count = redis.call('INCR', KEYS[1])
    if count == 1 then
        redis.call('EXPIRE', KEYS[1], ARGV[1])
    end
    return count
]]

local check = function (host)
    if type(host) ~= "string" or host == "" then
        logs:write("warning", "[main/services/user/guest_limit.lua] Не удалось определить адрес клиента")
        return nil, "common.host_unknown"
    end

    local ok, count, err = pcall(redis.command, redis, "EVAL", LIMIT_SCRIPT, 1, KEY_PREFIX .. host, TTL)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/guest_limit.lua] Ошибка Redis при проверке лимита. host: %s, error: %s",
                host, tostring(count)))
        return nil, "common.redis_error"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/guest_limit.lua] Ошибка Redis при проверке лимита. host: %s, error: %s",
                host, tostring(err)))
        return nil, "common.redis_error"
    end

    count = tonumber(count)

    if not count then
        logs:write("error",
            string.format("[main/services/user/guest_limit.lua] Redis вернул не число. host: %s",
                host))
        return nil, "common.redis_error"
    end

    if count > LIMIT then
        logs:write("warning",
            string.format("[main/services/user/guest_limit.lua] Превышен лимит гостевых входов. host: %s, count: %d",
                host, count))
        return nil, "auth.guest_limit"
    end

    logs:write("info",
        string.format("[main/services/user/guest_limit.lua] Лимит гостевых входов пройден. host: %s, count: %d",
            host, count))

    return true
end

return check