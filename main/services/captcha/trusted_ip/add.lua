-- main/services/captcha/trusted_ip/add.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.captcha.trusted_ip.constants")

local add = function (host)
    if type(host) ~= "string" or host == "" then
        logs:write("warning", "[main/services/captcha/trusted_ip/add.lua] Не удалось сохранить доверенный адрес клиента")
        return false
    end

    local hours = config.get_number("CAPTCHA_TRUSTED_TTL_HOURS")
    local ttl

    if not hours or hours < 1 then
        ttl = constants.DEFAULT_TTL_HOURS * 3600
    else
        ttl = math.floor(hours * 3600)
    end

    local ok, result, err = pcall(redis.command, redis, "SET", constants.KEY_PREFIX .. host, "1", "EX", ttl)

    if not ok or err or not result then
        logs:write("error",
            string.format("[main/services/captcha/trusted_ip/add.lua] Ошибка Redis при сохранении доверенного адреса. host: %s, error: %s",
                host, tostring(err or result)))
        return false
    end

    logs:write("info",
        string.format("[main/services/captcha/trusted_ip/add.lua] Адрес отмечен как доверенный. host: %s, ttl: %d",
            host, ttl))
    return true
end

return add