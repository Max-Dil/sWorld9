-- main/services/email/ticket/issue.lua
local redis = require("db.redis.redis")
local random_code = require("libs.random_code")
local ticket_ttl = require("services.email.ticket.ttl")
local constants = require("services.email.ticket.constants")
local logs = require("luhtp.logs")

local issue = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[main/services/email/ticket/issue.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local ticket = random_code.token(constants.TICKET_LENGTH)

    if not ticket then
        logs:write("error",
            string.format("[main/services/email/ticket/issue.lua] Не удалось сгенерировать тикет. user_id: %d",
                user_id))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis,
        "SETEX",
        constants.KEY_PREFIX .. ticket,
        ticket_ttl(),
        user_id)

    if not ok or err or not result then
        logs:write("error",
            string.format("[main/services/email/ticket/issue.lua] Ошибка Redis при сохранении тикета. user_id: %d, error: %s",
                user_id, tostring(err or result)))
        return nil, "email.store_failed"
    end

    logs:write("info",
        string.format("[main/services/email/ticket/issue.lua] Тикет сброса выдан. user_id: %d",
            user_id))

    return ticket
end

return issue