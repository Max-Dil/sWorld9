-- main/services/email/ticket/valid.lua
local constants = require("services.email.ticket.constants")

local valid = function (ticket)
    return type(ticket) == "string" and #ticket == constants.TICKET_LENGTH
        and ticket:match("^[%w]+$") ~= nil
end

return valid