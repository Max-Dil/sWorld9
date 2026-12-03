-- main/services/user/session/create.lua
local redis = require("db.redis.redis")
local postgres = require("db.postgres.postgres")
local uuid = require("libs.uuid")
local logs = require("luhtp.logs")
local config = require("libs.config")
local base64 = require("libs.base64")
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local mask = require("libs.mask")
local constants = require("services.user.session.constants")

local create = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/session/create.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/create.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    local ttl = config.get_number("SESSION_TTL")

    if not ttl or ttl < 1 then
        ttl = constants.DEFAULT_TTL
    end

    local token = base64.encode(scram_pbkdf2(uuid(), uuid(), 1))

    if user_id == 0 then
        local ok_guest, guest_result, guest_err = pcall(redis.command, redis,
            "SETEX",
            key_prefix_token .. token .. ":user_id",
            ttl,
            user_id)

        if not ok_guest then
            logs:write("error",
                string.format("[main/services/user/session/create.lua] Ошибка Redis при создании гостевой сессии. error: %s",
                    tostring(guest_result)))
            return nil, "session.create_failed"
        end

        if guest_err then
            logs:write("error",
                string.format("[main/services/user/session/create.lua] Ошибка Redis при создании гостевой сессии. error: %s",
                    tostring(guest_err)))
            return nil, "session.create_failed"
        end

        logs:write("info",
            string.format("[main/services/user/session/create.lua] Гостевая сессия создана. token: %s",
                mask(token)))
        return token, nil
    end

    local script = [[
        local user_key = KEYS[1]
        local token_prefix = KEYS[2]
        local user_id = ARGV[1]
        local new_token = ARGV[2]
        local ttl = tonumber(ARGV[3])

        local old = redis.call('GET', user_key)
        if old then
            redis.call('DEL', token_prefix .. old .. ':user_id')
        end

        redis.call('SETEX', token_prefix .. new_token .. ':user_id', ttl, user_id)
        redis.call('SETEX', user_key, ttl, new_token)
        return new_token
    ]]

    local ok, result, err = pcall(redis.command, redis,
        "EVAL",
        script,
        2,
        key_prefix_user .. user_id,
        key_prefix_token,
        user_id,
        token,
        ttl
    )

    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/create.lua] Ошибка выполнения Redis скрипта. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "session.create_failed"
    end

    if not result then
        logs:write("error",
            string.format("[main/services/user/session/create.lua] Redis команда вернула ошибку. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.create_failed"
    end

    if result == token then
        postgres:query([[
            UPDATE users SET last_login = now() WHERE id = $1
        ]], user_id)

        logs:write("info",
            string.format("[main/services/user/session/create.lua] Сессия успешно создана. user_id: %d, token: %s",
                user_id, mask(token)))
        return token, nil
    end

    logs:write("error",
        string.format("[main/services/user/session/create.lua] Ошибка создания сессии - результат не совпадает с токеном. user_id: %d, token: %s, result: %s",
            user_id, mask(token), tostring(result)))

    return nil, "session.create_failed"
end

return create