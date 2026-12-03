-- main/services/user/session/get_token.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local constants = require("services.user.session.constants")

local get_token = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/session/get_token.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/get_token.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    local user_key = key_prefix_user .. user_id

    local ok, token, err = pcall(redis.command, redis, "GET", user_key)
    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(token)))
        return nil, "session.get_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/session/get_token.lua] Ошибка Redis при получении токена. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.get_failed"
    end

    if not token then
        return nil, nil
    end

    return token
end

return get_token