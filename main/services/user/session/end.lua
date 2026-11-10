-- main/services/user/session/end.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")

local conf_key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
local conf_key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

if not conf_key_prefix_user or not conf_key_prefix_token then
    logs:write("error", "[services/user/session/end.lua] Не удалось загрузить конфиг session из .env")
    error("Не удалось загрузить конфиг session из .env")
end

local end_session = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/session/end.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local user_key = conf_key_prefix_user .. user_id

    local script = [[
        local user_key = KEYS[1]
        local token_prefix = KEYS[2]

        local old = redis.call('GET', user_key)
        if old then
            redis.call('DEL', token_prefix .. old .. ':user_id')
            redis.call('DEL', user_key)
        end

        if old then
            return 1
        end
        return 0
    ]]

    local ok, result, err = pcall(redis.command, redis,
        "EVAL",
        script,
        2,
        user_key,
        conf_key_prefix_token
    )

    if not ok then
        logs:write("error", string.format(
            "[services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "session.end_failed"
    end

    if err then
        logs:write("error", string.format(
            "[services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.end_failed"
    end

    if result == 1 then
        logs:write("info", string.format(
            "[services/user/session/end.lua] Сессия завершена. user_id: %d",
                user_id))
        return true
    end

    logs:write("info", string.format(
        "[services/user/session/end.lua] Активной сессии нет. user_id: %d",
            user_id))

    return true
end

return end_session