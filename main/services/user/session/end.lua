-- main/services/user/session/end.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local conf_load = require("conf.load")

local conf = conf_load("session")

if not conf then
    logs:write("error", "[services/user/session/end.lua] Не удалось загрузить конфиг session.json")
    error("Не удалось загрузить конфиг session.json")
end

local end_session = function (user_id)
    if type(user_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/session/end.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    local user_key = conf.key_prefix_user .. user_id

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
        conf.key_prefix_token
    )

    if not ok then
        logs:write("error", string.format(
            "[services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "Ошибка завершения сессии"
    end

    if err then
        logs:write("error", string.format(
            "[services/user/session/end.lua] Ошибка Redis при завершении сессии. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "Ошибка завершения сессии"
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
