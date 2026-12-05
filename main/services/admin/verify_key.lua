-- main/services/admin/verify_key.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local fingerprint = require("libs.fingerprint")
local safe_equal = require("libs.safe_equal")
local mask = require("libs.mask")

local MAX_KEY_LENGTH = 64

local verify_key = function (key, user_id, ip, user_agent)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] user_id не является целым числом. user_id: %s",
                tostring(user_id)))
        return false, nil
    end

    if type(key) ~= "string" or key == "" then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ администратора не передан. user_id: %d",
                user_id))
        return false, nil
    end

    if #key > MAX_KEY_LENGTH then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ администратора слишком длинный. user_id: %d, size: %d",
                user_id, #key))
        return false, nil
    end

    local key_prefix = config.get("ADMIN_KEY_PREFIX") or "admin:key:"

    local ok, value, err = pcall(redis.command, redis, "GET", key_prefix .. key)
    if not ok then
        logs:write("error",
            string.format("[main/services/admin/verify_key.lua] Ошибка Redis при проверке ключа. user_id: %d, error: %s",
                user_id, tostring(value)))
        return false, "admin.key_check_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/admin/verify_key.lua] Ошибка Redis при проверке ключа. user_id: %d, error: %s",
                user_id, tostring(err)))
        return false, "admin.key_check_failed"
    end

    if not value then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ не найден или истёк. user_id: %d, key: %s",
                user_id, mask(key)))
        return false, nil
    end

    local owner, ip_hash, ua_hash = value:match("^(%d+)|([^|]+)|([^|]+)$")

    if not owner or not ip_hash or not ua_hash then
        logs:write("error",
            string.format("[main/services/admin/verify_key.lua] Повреждённая запись ключа. user_id: %d", user_id))
        return false, "admin.key_check_failed"
    end

    if tonumber(owner) ~= user_id then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ принадлежит другому пользователю. user_id: %d, owner: %s",
                user_id, owner))
        return false, nil
    end

    if not safe_equal(ip_hash, fingerprint(tostring(ip), "admin.ip")) then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ использован с другого IP. user_id: %d, ip: %s",
                user_id, tostring(ip)))
        return false, nil
    end

    if not safe_equal(ua_hash, fingerprint(tostring(user_agent), "admin.ua")) then
        logs:write("warning",
            string.format("[main/services/admin/verify_key.lua] Ключ использован с другого User-Agent. user_id: %d",
                user_id))
        return false, nil
    end

    return true, nil
end

return verify_key