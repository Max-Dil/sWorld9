-- main/services/email/code/hash.lua
local scram_pbkdf2 = require("libs.scram_pbkdf2")
local base64 = require("libs.base64")
local constants = require("services.user.constants")

local hash = function (code, salt)
    local value, err = scram_pbkdf2(code, salt, constants.HASH_ITERATIONS)

    if not value then
        return nil, err
    end

    return base64.encode(value)
end

return hash