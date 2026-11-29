-- main/services/captcha/trusted_ip.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local logs = require("luhtp.logs")

local KEY_PREFIX = "captcha:trusted:"
local DEFAULT_TTL_HOURS = 256

local base_url = function ()
    local base = config.get("CAPTCHA_URL")
    if type(base) ~= "string" or base == "" then
        return nil
    end
    return base
end

local is_enabled = function ()
    return base_url() ~= nil
end

local get_ttl = function ()
    local hours = config.get_number("CAPTCHA_TRUSTED_TTL_HOURS")
    if not hours or hours < 1 then
        return DEFAULT_TTL_HOURS * 3600
    end
    return math.floor(hours * 3600)
end

local has = function (host)
    if not is_enabled() then
        print(3)
        return true
    end

    if type(host) ~= "string" or host == "" then
        print(4)
        logs:write("warning",
            "[services/captcha/trusted_ip.lua] Не удалось определить адрес клиента")
        return false
    end

    local ok, result, err = pcall(redis.command, redis, "EXISTS", KEY_PREFIX .. host)
    print(5, ok, err, result)

    if not ok or err then
        logs:write("error", string.format(
            "[services/captcha/trusted_ip.lua] Ошибка Redis при проверке доверенного адреса. host: %s, error: %s",
                host, tostring(err or result)))
        return false
    end

    print(6, result, type(result))
    return tonumber(result) == 1
end

local add = function (host)
    if type(host) ~= "string" or host == "" then
        logs:write("warning",
            "[services/captcha/trusted_ip.lua] Не удалось сохранить доверенный адрес клиента")
        return false
    end

    local ttl = get_ttl()
    local ok, result, err = pcall(redis.command, redis, "SET", KEY_PREFIX .. host, "1", "EX", ttl)

    if not ok or err or not result then
        logs:write("error", string.format(
            "[services/captcha/trusted_ip.lua] Ошибка Redis при сохранении доверенного адреса. host: %s, error: %s",
                host, tostring(err or result)))
        return false
    end

    logs:write("info", string.format(
        "[services/captcha/trusted_ip.lua] Адрес отмечен как доверенный. host: %s, ttl: %d",
            host, ttl))
    return true
end

local exports = {}

exports.is_enabled = is_enabled
exports.has = has
exports.add = add

return exports