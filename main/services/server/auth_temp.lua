-- main/services/server/auth_temp.lua
local redis = require("db.redis.redis")
local session_get_id = require("services.user.session.get_id")
local config = require("libs.config")
local uuid = require("libs.uuid")
local logs = require("luhtp.logs")

local CODE_PREFIX = "server:auth:code:"
local DEFAULT_TTL = 180
local MAX_TOKEN_LENGTH = 256

local get_ttl = function ()
    local ttl = config.get_number("SERVER_AUTH_CODE_TTL")

    if not ttl or ttl < 1 then
        return DEFAULT_TTL
    end

    return ttl
end

local auth_temp = function (token)
    if type(token) ~= "string" then
        logs:write("warning", string.format(
            "[services/server/auth_temp.lua] Токен не является строкой. тип: %s",
                type(token)))
        return nil, "Неверный токен"
    end

    if token == "" then
        logs:write("warning", "[services/server/auth_temp.lua] Передан пустой токен")
        return nil, "Неверный токен"
    end

    if #token > MAX_TOKEN_LENGTH then
        logs:write("warning", string.format(
            "[services/server/auth_temp.lua] Токен слишком большой. размер: %d",
                #token))
        return nil, "Неверный токен"
    end

    local user_id, err = session_get_id(token)

    if not user_id then
        logs:write("warning", string.format(
            "[services/server/auth_temp.lua] Не удалось проверить сессию. error: %s",
                tostring(err)))
        return nil, err or "Сессия не найдена или истекла"
    end

    local code = uuid()
    local ttl = get_ttl()

    local ok, result, set_err = pcall(redis.command, redis,
        "SETEX", CODE_PREFIX .. code, ttl, token)

    if not ok then
        logs:write("error", string.format(
            "[services/server/auth_temp.lua] Ошибка Redis при сохранении кода. user_id: %d, error: %s",
                user_id, tostring(result)))
        return nil, "Ошибка при создании временного кода"
    end

    if not result then
        logs:write("error", string.format(
            "[services/server/auth_temp.lua] Redis не сохранил код. user_id: %d, error: %s",
                user_id, tostring(set_err)))
        return nil, "Ошибка при создании временного кода"
    end

    logs:write("info", string.format(
        "[services/server/auth_temp.lua] Временный код создан. user_id: %d, ttl: %d",
            user_id, ttl))

    return code
end

return auth_temp