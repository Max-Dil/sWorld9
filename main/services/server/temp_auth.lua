-- main/services/server/temp_auth.lua
local redis = require("db.redis.redis")
local session_get_id = require("services.user.session.get_id")
local logs = require("luhtp.logs")
local mask = require("libs.mask")

local CODE_PREFIX = "server:auth:code:"

local CONSUME_CODE_SCRIPT = [[
    local token = redis.call('GET', KEYS[1])
    if token then
        redis.call('DEL', KEYS[1])
    end
    return token
]]

local temp_auth = function (code)
    if type(code) ~= "string" then
        logs:write("warning",
            string.format("[main/services/server/temp_auth.lua] Код не является строкой. тип: %s",
                type(code)))
        return nil, nil, nil, "server.code_invalid"
    end

    if code == "" then
        logs:write("warning", "[main/services/server/temp_auth.lua] Передан пустой код")
        return nil, nil, nil, "server.code_invalid"
    end

    if #code > 64 then
        logs:write("warning",
            string.format("[main/services/server/temp_auth.lua] Код слишком большой. размер: %d",
                #code))
        return nil, nil, nil, "server.code_invalid"
    end

    if not code:match("^[%w%-_]+$") then
        logs:write("warning",
            string.format("[main/services/server/temp_auth.lua] Код содержит недопустимые символы. код: %s",
                mask(code)))
        return nil, nil, nil, "server.code_invalid"
    end

    local ok, value, err = pcall(redis.command, redis, "EVAL", CONSUME_CODE_SCRIPT, 1, CODE_PREFIX .. code)

    if not ok then
        logs:write("error",
            string.format("[main/services/server/temp_auth.lua] Ошибка Redis при получении кода. error: %s",
                tostring(value)))
        return nil, nil, nil, "server.code_check_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/server/temp_auth.lua] Ошибка Redis при получении кода. error: %s",
                tostring(err)))
        return nil, nil, nil, "server.code_check_failed"
    end

    if not value then
        logs:write("warning",
            string.format("[main/services/server/temp_auth.lua] Код не найден или истёк. код: %s",
                mask(code)))
        return nil, nil, nil, "server.code_not_found"
    end

    local server_id_str, token = string.match(value, "^(%d+)|(.+)$")
    local server_id

    if server_id_str then
        server_id = tonumber(server_id_str)
    else
        token = value
        server_id = 0
    end

    if not server_id or server_id % 1 ~= 0 or server_id < 0 then
        logs:write("error",
            string.format("[main/services/server/temp_auth.lua] Код содержит не валидный server_id. код: %s, server_id: %s",
                mask(code), tostring(server_id_str)))
        return nil, nil, nil, "server.code_invalid"
    end

    local user_id, session_err = session_get_id(token)

    if not user_id then
        logs:write("warning",
            string.format("[main/services/server/temp_auth.lua] Сессия по коду недействительна. error: %s",
                tostring(session_err)))
        return nil, nil, nil, session_err or "session.not_found"
    end

    logs:write("info",
        string.format("[main/services/server/temp_auth.lua] Код успешно обменян на сессию. user_id: %d, server_id: %d",
            user_id, server_id))

    return token, user_id, server_id, nil
end

return temp_auth