-- main/services/email/send/get_timeout.lua
local config = require("libs.config")
local constants = require("services.email.send.constants")

local get_timeout = function ()
    local timeout_ms = config.get_number("EMAIL_TIMEOUT_MS")

    if not timeout_ms or timeout_ms < 1 then
        return constants.DEFAULT_TIMEOUT_MS
    end

    return timeout_ms
end

return get_timeout