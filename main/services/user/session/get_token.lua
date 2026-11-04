-- main/services/user/session/get_token.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local conf_load = require("conf.load")

local conf = conf_load("session")

if not conf then
    logs:write("error", "[services/user/session/get_token.lua] Не удалось загрузить конфиг session.json")
    error("Не удалось загрузить конфиг session.json")
end

local get_token = function (user_id)
    if type(user_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/session/get_token.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    local user_key = conf.key_prefix_user .. user_id

    local ok, token, err = pcall(redis.command, redis, "GET", user_key)
    if not ok then
        logs:write("error", string.format(
            "[services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(token)))
        return nil, "Ошибка получения сессии"
    end

    if err then
        logs:write("error", string.format(
            "[services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "Ошибка получения сессии"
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
