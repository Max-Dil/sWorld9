-- main/services/server/auth_temp/auth_temp.lua
local redis = require("db.redis.redis")
local session_get_id = require("services.user.session.get_id")
local uuid = require("libs.uuid")
local logs = require("luhtp.logs")
local constants = require("services.server.auth_temp.constants")
local get_ttl = require("services.server.auth_temp.get_ttl")

local auth_temp = function (token, server_id)
    if type(token) ~= "string" then
        logs:write("warning",
            string.format("[main/services/server/auth_temp/auth_temp.lua] Токен не является строкой. тип: %s",
                type(token)))
        return nil, "server.token_invalid"
    end

    if token == "" then
        logs:write("warning", "[main/services/server/auth_temp/auth_temp.lua] Передан пустой токен")
        return nil, "server.token_invalid"
    end

    if #token > 43 then
        logs:write("warning",
            string.format("[main/services/server/auth_temp/auth_temp.lua] Токен слишком большой. размер: %d",
                #token))
        return nil, "server.token_invalid"
    end

    if server_id ~= nil then
        if type(server_id) ~= "number" or server_id % 1 ~= 0 or server_id < 1 then
            logs:write("warning",
                string.format("[main/services/server/auth_temp/auth_temp.lua] server_id не является целым числом. server_id: %s, тип: %s",
                    tostring(server_id), type(server_id)))
            return nil, "server.server_id_invalid"
        end
    else
        server_id = 0
    end

    local user_id, err = session_get_id(token)

    if not user_id then
        logs:write("warning",
            string.format("[main/services/server/auth_temp/auth_temp.lua] Не удалось проверить сессию. error: %s",
                tostring(err)))
        return nil, err or "session.not_found"
    end

    local code = uuid()
    local ttl = get_ttl()
    local value = string.format("%d|%s", server_id, token)

    local ok, result, set_err = pcall(redis.command, redis, "SETEX", constants.CODE_PREFIX .. code, ttl, value)

    if not ok then
        logs:write("error",
            string.format("[main/services/server/auth_temp/auth_temp.lua] Ошибка Redis при сохранении кода. user_id: %d, error: %s",
                user_id, tostring(result)))
        return nil, "server.temp_code_failed"
    end

    if not result then
        logs:write("error",
            string.format("[main/services/server/auth_temp/auth_temp.lua] Redis не сохранил код. user_id: %d, error: %s",
                user_id, tostring(set_err)))
        return nil, "server.temp_code_failed"
    end

    logs:write("info",
        string.format("[main/services/server/auth_temp/auth_temp.lua] Временный код создан. user_id: %d, server_id: %d, ttl: %d",
            user_id, server_id, ttl))

    return code
end

return auth_temp