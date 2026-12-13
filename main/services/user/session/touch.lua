-- main/services/user/session/touch.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.user.session.constants")

local TOUCH_SCRIPT = [[
    local token_key = KEYS[1]
    local user_prefix = KEYS[2]
    local token = ARGV[1]
    local expected_user_id = ARGV[2]
    local ttl = tonumber(ARGV[3])

    local user_id = redis.call('GET', token_key)
    if not user_id then
        return -1
    end

    if user_id ~= expected_user_id then
        return -2
    end

    if user_id == '0' then
        redis.call('EXPIRE', token_key, ttl)
        return 0
    end

    local user_key = user_prefix .. user_id
    local stored = redis.call('GET', user_key)
    if not stored or stored ~= token then
        return -2
    end

    redis.call('EXPIRE', token_key, ttl)
    redis.call('EXPIRE', user_key, ttl)
    return 1
]]

local touch = function (token, user_id)
    if type(token) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/session/touch.lua] Не передали токен сессии. тип: %s",
                type(token)))
        return nil, "session.token_required"
    end

    if token == "" then
        logs:write("warning", "[main/services/user/session/touch.lua] Передан пустой токен сессии")
        return nil, "session.token_required"
    end

    if #token > 43 then
        logs:write("warning",
            string.format("[main/services/user/session/touch.lua] Токен слишком большой. размер: %d",
                #token))
        return nil, "session.token_too_long"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/session/touch.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/touch.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    local ttl = config.get_number("SESSION_TTL")

    if not ttl or ttl < 1 then
        ttl = constants.DEFAULT_TTL
    end

    local ok, result, err = pcall(redis.command, redis,
        "EVAL",
        TOUCH_SCRIPT,
        2,
        key_prefix_token .. token .. ":user_id",
        key_prefix_user,
        token,
        tostring(user_id),
        ttl)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/touch.lua] Ошибка Redis при продлении сессии. user_id: %s, ошибка: %s",
                tostring(user_id), tostring(result)))
        return nil, "session.touch_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/session/touch.lua] Ошибка Redis при продлении сессии. user_id: %s, ошибка: %s",
                tostring(user_id), tostring(err)))
        return nil, "session.touch_failed"
    end

    local code = tonumber(result)

    if code == 1 or code == 0 then
        logs:write("info",
            string.format("[main/services/user/session/touch.lua] Сессия продлена. user_id: %s, ttl: %d",
                tostring(user_id), ttl))
        return true
    end

    if code == -1 then
        logs:write("warning",
            string.format("[main/services/user/session/touch.lua] Сессия не найдена. user_id: %s",
                tostring(user_id)))
        return nil, "session.not_found"
    end

    if code == -2 then
        logs:write("warning",
            string.format("[main/services/user/session/touch.lua] Сессия устарела. user_id: %s",
                tostring(user_id)))
        return nil, "session.expired"
    end

    logs:write("error",
        string.format("[main/services/user/session/touch.lua] Неизвестный ответ Redis при продлении сессии. user_id: %s, ответ: %s",
            tostring(user_id), tostring(result)))

    return nil, "session.touch_failed"
end

return touch