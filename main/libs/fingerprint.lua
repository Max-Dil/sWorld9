-- main/libs/fingerprint.lua
local base64 = require("libs.base64")
local scram_pbkdf2 = require("libs.scram_pbkdf2")

local fingerprint = function (value, salt)
    if type(value) ~= "string" then
        value = tostring(value)
    end

    return base64.encode(scram_pbkdf2(value, salt, 1))
end

return fingerprint