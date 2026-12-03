-- main/services/email/code/consume.lua
local redis = require("db.redis.redis")
local code_key = require("services.email.code.key")
local attempts_clear = require("services.email.attempts.clear")
local constants = require("services.email.code.constants")
local logs = require("luhtp.logs")

local consume = function (scope, identity)
    if type(scope) ~= "string" or scope == "" or #scope > constants.MAX_SCOPE_LENGTH
        or type(identity) ~= "string" or identity == "" or #identity > constants.MAX_IDENTITY_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/consume.lua] Некорректный ключ удаления кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", code_key(scope, identity))

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/code/consume.lua] Ошибка Redis при удалении кода. scope: %s, error: %s",
                scope, tostring(err or result)))
        return nil, "email.store_failed"
    end

    attempts_clear(scope, identity)

    return true
end

return consume