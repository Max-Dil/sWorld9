-- main/services/captcha/trusted_ip/has.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local constants = require("services.captcha.trusted_ip.constants")
local is_enabled = require("services.captcha.trusted_ip.is_enabled")

local has = function (host)
    if not is_enabled() then
        return true
    end

    if type(host) ~= "string" or host == "" then
        logs:write("warning", "[main/services/captcha/trusted_ip/has.lua] Не удалось определить адрес клиента")
        return false
    end

    local ok, result, err = pcall(redis.command, redis, "EXISTS", constants.KEY_PREFIX .. host)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/captcha/trusted_ip/has.lua] Ошибка Redis при проверке доверенного адреса. host: %s, error: %s",
                host, tostring(err or result)))
        return false
    end

    return tonumber(result) == 1
end

return has