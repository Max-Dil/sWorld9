-- main/services/email/reset_request/get_limit.lua
local config = require("libs.config")
local constants = require("services.email.reset_request.constants")

local get_limit = function ()
    local limit = config.get_number("EMAIL_RESET_LIMIT_PER_HOUR")

    if not limit or limit < 1 then
        return constants.DEFAULT_LIMIT
    end

    return math.floor(limit)
end

return get_limit