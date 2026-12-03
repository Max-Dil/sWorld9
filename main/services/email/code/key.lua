-- main/services/email/code/key.lua
local logs = require("luhtp.logs")
local constants = require("services.email.code.constants")

local key = function (scope, identity)
    if type(scope) ~= "string" or scope == "" or #scope > constants.MAX_SCOPE_LENGTH
        or type(identity) ~= "string" or identity == "" or #identity > constants.MAX_IDENTITY_LENGTH then
        logs:write("warning",
            string.format("[main/services/email/code/key.lua] Некорректный ключ кода. scope: %s",
                tostring(scope)))
        return nil, "email.store_failed"
    end

    return constants.KEY_PREFIX .. scope .. ":" .. identity
end

return key