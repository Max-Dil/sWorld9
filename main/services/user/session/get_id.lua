-- main/services/user/session/get_id.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local config = require("libs.config")
local mask = require("libs.mask")
local constants = require("services.user.session.constants")

local get_id = function (token)
    if type(token) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/session/get_id.lua] Не передали токен сессии. тип: %s",
                type(token)))
        return nil, "session.token_required"
    end

    if token == "" then
        logs:write("warning", "[main/services/user/session/get_id.lua] Передан пустой токен сессии")
        return nil, "session.token_required"
    end

    if #token > 43 then
        logs:write("warning",
            string.format("[main/services/user/session/get_id.lua] Токен слишком большой. size: %s",
                #token))
        return nil, "session.token_too_long"
    end

    local key_prefix_user = config.get("SESSION_KEY_PREFIX_USER")
    local key_prefix_token = config.get("SESSION_KEY_PREFIX_TOKEN")

    if not key_prefix_user or key_prefix_token == nil then
        logs:write("error", "[main/services/user/session/get_id.lua] Не удалось загрузить конфиг session из .env")
        return nil, constants.ERROR_CODE
    end

    local token_key = key_prefix_token .. token .. ":user_id"

    local ok, user_id, err = pcall(redis.command, redis, "GET", token_key)
    if not ok then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Ошибка выполнения Redis команды при получении user_id по токену. token: %s, ошибка: %s",
                mask(token), tostring(user_id)))
        return nil, "session.get_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Ошибка Redis при получении user_id по токену. token: %s, ошибка: %s",
                mask(token), tostring(err)))
        return nil, "session.get_failed"
    end

    if not user_id then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Сессия не найдена или истекла. token: %s",
                mask(token)))
        return nil, "session.not_found"
    end

    local numeric_user_id = tonumber(user_id)
    if not numeric_user_id then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Не удалось преобразовать user_id в число. token: %s, user_id: %s",
                mask(token), user_id))
        return nil, "session.invalid_user_id"
    end

    if numeric_user_id == 0 then
        logs:write("info",
            string.format("[main/services/user/session/get_id.lua] Гостевая сессия проверена. token: %s, user_id: 0",
                mask(token)))
        return 0, nil
    end

    local user_key = key_prefix_user .. user_id

    local ok_stored, stored_token, err_stored = pcall(redis.command, redis, "GET", user_key)
    if not ok_stored then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Ошибка выполнения Redis команды при получении токена по user_id. token: %s, user_id: %s, ошибка: %s",
                mask(token), user_id, tostring(stored_token)))
        return nil, "session.get_failed"
    end

    if err_stored then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Ошибка Redis при получении токена по user_id. token: %s, user_id: %s, ошибка: %s",
                mask(token), user_id, tostring(err_stored)))
        return nil, "session.get_failed"
    end

    if stored_token ~= token then
        logs:write("error",
            string.format("[main/services/user/session/get_id.lua] Сессия устарела - токен не совпадает. token: %s, user_id: %s, stored_token: %s",
                mask(token), user_id, mask(stored_token)))
        pcall(redis.command, redis, "DEL", token_key)
        return nil, "session.expired"
    end

    logs:write("info",
        string.format("[main/services/user/session/get_id.lua] Сессия успешно проверена. token: %s, user_id: %d",
            mask(token), numeric_user_id))

    return numeric_user_id, nil
end

return get_id