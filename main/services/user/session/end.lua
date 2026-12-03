-- main/services/user/session/end.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local mask = require("libs.mask")
local constants = require("services.user.session.constants")

local end_session = function (user_id, token)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/session/end.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/end.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    if user_id == 0 then
        if type(token) ~= "string" or token == "" or #token > 43 then
            logs:write("warning", "[main/services/user/session/end.lua] Для гостевой сессии не передан валидный токен, завершать нечего")
            return true
        end

        local ok_guest, guest_result, guest_err = pcall(redis.command, redis,
            "DEL",
            key_prefix_token .. token .. ":user_id")

        if not ok_guest then
            logs:write("error",
                string.format("[main/services/user/session/end.lua] Ошибка Redis при завершении гостевой сессии. error: %s",
                    tostring(guest_result)))
            return nil, "session.end_failed"
        end

        if guest_err then
            logs:write("error",
                string.format("[main/services/user/session/end.lua] Ошибка Redis при завершении гостевой сессии. error: %s",
                    tostring(guest_err)))
            return nil, "session.end_failed"
        end

        logs:write("info",
            string.format("[main/services/user/session/end.lua] Гостевая сессия завершена. token: %s",
                mask(token)))
        return true
    end

    local user_key = key_prefix_user .. user_id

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
        key_prefix_token
    )

    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "session.end_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "session.end_failed"
    end

    if result == 1 then
        logs:write("info",
            string.format("[main/services/user/session/end.lua] Сессия завершена. user_id: %d",
                user_id))
        return true
    end

    logs:write("info",
        string.format("[main/services/user/session/end.lua] Активной сессии нет. user_id: %d",
            user_id))

    return true
end

return end_session