-- main/db/redis/redis.lua
local redis = require("redis")
local conf_load = require("conf.load")
local logs = require("luhtp.logs")

local init = function (self)
    local conf_redis = conf_load("redis")
    local conn, err = redis.open(conf_redis.host, conf_redis.port, conf_redis.timeout_ms)
    if not conn then
        logs:write("error",
            string.format("[main/db/redis/redis.lua] Error open connection to redis. error: %s, host: %s, port: %d, timeout_ms: %d",
                err, conf_redis.host, conf_redis.port, conf_redis.timeout_ms))
        return nil, err
    end
    self.conn = conn
    return true
end

local command = function (self, ...)
    if not self.conn then
        logs:write("error", "redis: not connected")
        return nil, "redis: not connected"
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