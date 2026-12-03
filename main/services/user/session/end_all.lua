-- main/services/user/session/end_all.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local logs = require("luhtp.logs")
local constants = require("services.user.session.constants")

local script = [[
    local user_key = KEYS[1]
    local token_prefix = KEYS[2]

    local token = redis.call('GET', user_key)
    if token then
        redis.call('DEL', token_prefix .. token .. ':user_id')
        redis.call('DEL', user_key)
        return 1
    end

    return 0
]]

local end_all = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/session/end_all.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/end_all.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    if user_id <= 0 then
        return true
    end

    local ok, result, err = pcall(redis.command, redis,
        "EVAL",
        script,
        2,
        key_prefix_user .. user_id,
        key_prefix_token)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/end_all.lua] Ошибка Redis при завершении сессий. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "session.end_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/session/end_all.lua] Ошибка Redis при завершении сессий. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.end_failed"
    end

    if tonumber(result) == 1 then
        logs:write("info",
            string.format("[main/services/user/session/end_all.lua] Сессии завершены. user_id: %d",
                user_id))
    else
        logs:write("info",
            string.format("[main/services/user/session/end_all.lua] Активных сессий нет. user_id: %d",
                user_id))
    end

    return true
end

return end_all