-- main/services/email/ticket/ttl.lua
local config = require("libs.config")
local constants = require("services.email.ticket.constants")

local ttl = function ()
    local value = config.get_number("EMAIL_TICKET_TTL_SECONDS")

    if not value or value < 60 then
        return constants.DEFAULT_TTL
    end

    return math.floor(value)
end

return ttl