-- main/services/server/get_list.lua
local postgres = require("db.postgres.postgres")
local redis = require("db.redis.redis")
local cjson = require("cjson")
local logs = require("luhtp.logs")

local CACHE_KEY = "servers:list"
local CACHE_TTL = 60

local get_list = function ()
    local ok_get, cached = pcall(redis.command, redis, "GET", CACHE_KEY)
    if not ok_get then
        logs:write("error",
            string.format("[main/services/server/get_list.lua] Ошибка Redis при получении кэша. ошибка: %s",
                tostring(cached)))
    end

    if cached then
        logs:write("info", "[main/services/server/get_list.lua] Список серверов получен из кэша")
        return cached
    end

    local rows, err, state = postgres:query([[
        SELECT id, mode, name, domain, host, port, max_players, is_premium, created_at
        FROM servers
        ORDER BY id ASC
    ]])

    if not rows then
        logs:write("error",
            string.format("[main/services/server/get_list.lua] Ошибка запроса списка серверов. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "server.list_failed"
    end

    if #rows == 0 then
        local ok_set_empty, set_err_empty = pcall(redis.command, redis, "SETEX", CACHE_KEY, CACHE_TTL, "[]")
        if not ok_set_empty then
            logs:write("error",
                string.format("[main/services/server/get_list.lua] Ошибка Redis при сохранении кэша. ошибка: %s",
                    tostring(set_err_empty)))
        end

        logs:write("info", "[main/services/server/get_list.lua] Список серверов пуст")
        return "[]"
    end

    local ok_encode, encoded = pcall(cjson.encode, rows)
    if not ok_encode then
        logs:write("error",
            string.format("[main/services/server/get_list.lua] Ошибка кодирования JSON. error: %s",
                tostring(encoded)))
        return nil, "server.list_encode_failed"
    end

    local ok_set, set_err = pcall(redis.command, redis, "SETEX", CACHE_KEY, CACHE_TTL, encoded)
    if not ok_set then
        logs:write("error",
            string.format("[main/services/server/get_list.lua] Ошибка Redis при сохранении кэша. ошибка: %s",
                tostring(set_err)))
    end

    logs:write("info",
        string.format("[main/services/server/get_list.lua] Список серверов получен из БД. количество: %d",
            #rows))

    return encoded
end

return get_list