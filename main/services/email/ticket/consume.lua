-- main/services/email/ticket/consume.lua
local redis = require("db.redis.redis")
local ticket_valid = require("services.email.ticket.valid")
local constants = require("services.email.ticket.constants")
local logs = require("luhtp.logs")

local consume = function (ticket)
    if not ticket_valid(ticket) then
        logs:write("warning", "[main/services/email/ticket/consume.lua] Некорректный тикет для удаления")
        return nil, "email.ticket_invalid"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", constants.KEY_PREFIX .. ticket)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/ticket/consume.lua] Ошибка Redis при удалении тикета. error: %s",
                tostring(err or result)))
        return nil, "email.store_failed"
    end

    return true
end

return consume