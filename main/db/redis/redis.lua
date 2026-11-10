-- main/db/redis/redis.lua
local redis = require("redis")
local config = require("libs.config")
local logs = require("luhtp.logs")

local init = function (self)
    local redis_host = config.get("REDIS_HOST")
    local redis_port = config.get_number("REDIS_PORT")
    local redis_timeout_ms = config.get_number("REDIS_TIMEOUT_MS")

    local conn, err = redis.open(redis_host, redis_port, redis_timeout_ms)
    if not conn then
        logs:write("error",
            string.format("[main/db/redis/redis.lua] Error open connection to redis. error: %s, host: %s, port: %s, timeout_ms: %s",
                err, tostring(redis_host), tostring(redis_port), tostring(redis_timeout_ms)))
        return nil, err
    end

    self.conn = conn
    return true
end

local command = function (self, ...)
    if not self.conn then
        logs:write("error", "db.redis_not_connected")
        return nil, "db.redis_not_connected"
    end

    return self.conn:command(...)
end

local close = function (self)
    if self.conn then
        self.conn:close()
        self.conn = nil
    end

    return true
end

local exports = {}

exports.init = init
exports.command = command
exports.close = close

return exports