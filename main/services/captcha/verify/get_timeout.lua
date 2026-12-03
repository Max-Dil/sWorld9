-- main/services/captcha/verify/get_timeout.lua
local config = require("libs.config")
local constants = require("services.captcha.verify.constants")

local get_timeout = function ()
    local value = config.get_number("CAPTCHA_TIMEOUT_MS")
    if not value or value < 1 then
        return constants.DEFAULT_TIMEOUT_MS
    end
    return value
end

return get_timeout