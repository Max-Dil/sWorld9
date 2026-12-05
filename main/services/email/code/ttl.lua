-- main/services/email/code/ttl.lua
local config = require("libs.config")
local retention = require("config.retention")
local constants = require("services.email.code.constants")

local ttl = function ()
    local value = config.get_number("EMAIL_CODE_TTL_SECONDS")

    if not value or value < 60 then
        value = retention.email_code_ttl_sec
    end

    if not value or value < 60 then
        return constants.DEFAULT_TTL
    end

    return math.floor(value)
end

return ttl