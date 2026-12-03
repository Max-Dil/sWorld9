-- main/services/email/ticket/resolve.lua
local redis = require("db.redis.redis")
local ticket_valid = require("services.email.ticket.valid")
local constants = require("services.email.ticket.constants")
local logs = require("luhtp.logs")

local resolve = function (ticket)
    if not ticket_valid(ticket) then
        logs:write("warning", "[main/services/email/ticket/resolve.lua] Некорректный тикет сброса")
        return nil, "email.ticket_invalid"
    end

    local ok, value, err = pcall(redis.command, redis, "GET", constants.KEY_PREFIX .. ticket)

    if not ok or err then
        logs:write("error",
            string.format("[main/services/email/ticket/resolve.lua] Ошибка Redis при чтении тикета. error: %s",
                tostring(err or value)))
        return nil, "email.store_failed"
    end

    if not value then
        logs:write("warning", "[main/services/email/ticket/resolve.lua] Тикет не найден или истёк")
        return nil, "email.ticket_invalid"
    end

    local user_id = tonumber(value)

    if not user_id or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("error",
            string.format("[main/services/email/ticket/resolve.lua] Некорректный user_id в тикете. user_id: %s",
                tostring(value)))
        return nil, "email.ticket_invalid"
    end

    return user_id
end

return resolve