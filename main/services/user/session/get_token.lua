-- main/services/user/session/get_token.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")

local conf_key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
local conf_key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

if not conf_key_prefix_user or not conf_key_prefix_token then
    logs:write("error", "[services/user/session/get_token.lua] Не удалось загрузить конфиг session из .env")
    error("Не удалось загрузить конфиг session из .env")
end

local get_token = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/session/get_token.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local user_key = conf_key_prefix_user .. user_id

    local ok, token, err = pcall(redis.command, redis, "GET", user_key)
    if not ok then
        logs:write("error", string.format(
            "[services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(token)))
        return nil, "session.get_failed"
    end

    if err then
        logs:write("error", string.format(
            "[services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.get_failed"
    end

    if not token then
        logs:write("info", string.format(
            "[services/user/session/get_token.lua] Активная сессия не найдена. user_id: %d",
                user_id))
        return nil, nil
    end

    logs:write("info", string.format(
        "[services/user/session/get_token.lua] Токен получен. user_id: %d",
            user_id))

    return token
end

return get_token
