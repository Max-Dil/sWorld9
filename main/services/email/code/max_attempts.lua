-- main/services/email/code/max_attempts.lua
local config = require("libs.config")
local constants = require("services.email.code.constants")

local max_attempts = function ()
    local value = config.get_number("EMAIL_MAX_CODE_ATTEMPTS")

    if not value or value < 1 then
        return constants.DEFAULT_MAX_ATTEMPTS
    end

    return math.floor(value)
end

return max_attempts