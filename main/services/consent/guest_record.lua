-- main/services/consent/guest_record.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local current_version = require("services.consent.current_version")
local constants = require("services.user.session.constants")

local guest_record = function (token, ip, user_agent)
    if type(token) ~= "string" or token == "" then
        logs:write("warning",
            string.format("[main/services/consent/guest_record.lua] Не передан токен гостевой сессии. ip: %s",
                tostring(ip)))
        return nil, "session.token_required"
    end

    local key_prefix = config.get("CONSENT_GUEST_KEY_PREFIX") or "consent:guest:"
    local ttl = config.get_number("SESSION_TTL")

    if not ttl or ttl < 1 then
        ttl = constants.DEFAULT_TTL
    end

    local value = string.format("%s|%s|%s", current_version(), tostring(ip), tostring(user_agent))

    local ok, result, err = pcall(redis.command, redis, "SETEX", key_prefix .. token, ttl, value)

    if not ok then
        logs:write("error",
            string.format("[main/services/consent/guest_record.lua] Ошибка Redis при записи согласия гостя. error: %s",
                tostring(result)))
        return nil, "consent.record_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/consent/guest_record.lua] Ошибка Redis при записи согласия гостя. error: %s",
                tostring(err)))
        return nil, "consent.record_failed"
    end

    logs:write("info",
        string.format("[main/services/consent/guest_record.lua] Согласие гостевой сессии зафиксировано. ttl: %d", ttl))

    return true
end

return guest_record