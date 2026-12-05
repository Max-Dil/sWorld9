-- main/services/admin/issue_key.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local uuid = require("libs.uuid")
local base64 = require("libs.base64")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local fingerprint = require("libs.fingerprint")
local mask = require("libs.mask")

local DEFAULT_TTL = 43200

local issue_key = function (user_id, ip, user_agent)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning",
            string.format("[main/services/admin/issue_key.lua] user_id не является идентификатором аккаунта. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix = config.get("ADMIN_KEY_PREFIX") or "admin:key:"
    local user_prefix = config.get("ADMIN_KEY_USER_PREFIX") or "admin:user:"
    local ttl = config.get_number("ADMIN_KEY_TTL")

    if not ttl or ttl < 60 then
        ttl = DEFAULT_TTL
    end

    local key = base64.encode(scram_pbkdf2(uuid(), uuid(), 1))
    local value = string.format("%d|%s|%s", user_id, fingerprint(tostring(ip), "admin.ip"),
        fingerprint(tostring(user_agent), "admin.ua"))

    local ok_old, old_key, old_err = pcall(redis.command, redis, "GET", user_prefix .. user_id)
    if not ok_old then
        logs:write("error",
            string.format("[main/services/admin/issue_key.lua] Ошибка Redis при получении прошлого ключа. user_id: %d, error: %s",
                user_id, tostring(old_key)))
        return nil, "admin.key_issue_failed"
    end

    if old_err then
        logs:write("error",
            string.format("[main/services/admin/issue_key.lua] Ошибка Redis при получении прошлого ключа. user_id: %d, error: %s",
                user_id, tostring(old_err)))
        return nil, "admin.key_issue_failed"
    end

    if old_key and old_key ~= "" then
        local ok_del, _, del_err = pcall(redis.command, redis, "DEL", key_prefix .. old_key)
        if not ok_del or del_err then
            logs:write("warning",
                string.format("[main/services/admin/issue_key.lua] Не удалось удалить прошлый ключ. user_id: %d",
                    user_id))
        end
    end

    local ok_set, _, set_err = pcall(redis.command, redis, "SETEX", key_prefix .. key, ttl, value)
    if not ok_set or set_err then
        logs:write("error",
            string.format("[main/services/admin/issue_key.lua] Не удалось сохранить ключ администратора. user_id: %d, error: %s",
                user_id, tostring(set_err)))
        return nil, "admin.key_issue_failed"
    end

    local ok_user, _, user_err = pcall(redis.command, redis, "SETEX", user_prefix .. user_id, ttl, key)
    if not ok_user or user_err then
        logs:write("error",
            string.format("[main/services/admin/issue_key.lua] Не удалось сохранить указатель ключа. user_id: %d, error: %s",
                user_id, tostring(user_err)))
        return nil, "admin.key_issue_failed"
    end

    logs:write("info",
        string.format("[main/services/admin/issue_key.lua] Ключ администратора выдан и прошлый инвалидирован. user_id: %d, key: %s, ttl: %d",
            user_id, mask(key), ttl))

    return key, nil, ttl
end

return issue_key