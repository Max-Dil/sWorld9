-- main/services/email/ticket.lua
local redis = require("db.redis.redis")
local config = require("libs.config")
local random_code = require("libs.random_code")
local logs = require("luhtp.logs")

local KEY_PREFIX = "email:ticket:"
local DEFAULT_TTL = 600
local TICKET_LENGTH = 32

local get_ttl = function ()
    local ttl = config.get_number("EMAIL_TICKET_TTL_SECONDS")

    if not ttl or ttl < 60 then
        return DEFAULT_TTL
    end

    return math.floor(ttl)
end

local valid_ticket = function (ticket)
    return type(ticket) == "string" and #ticket == TICKET_LENGTH and ticket:match("^[%w]+$") ~= nil
end

local issue = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning", string.format(
            "[services/email/ticket.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local ticket = random_code.token(TICKET_LENGTH)

    if not ticket then
        logs:write("error", string.format(
            "[services/email/ticket.lua] Не удалось сгенерировать тикет. user_id: %d",
                user_id))
        return nil, "email.store_failed"
    end

    local ok, result, err = pcall(redis.command, redis,
        "SETEX",
        KEY_PREFIX .. ticket,
        get_ttl(),
        user_id)

    if not ok or err or not result then
        logs:write("error", string.format(
            "[services/email/ticket.lua] Ошибка Redis при сохранении тикета. user_id: %d, error: %s",
                user_id, tostring(err or result)))
        return nil, "email.store_failed"
    end

    logs:write("info", string.format(
        "[services/email/ticket.lua] Тикет сброса выдан. user_id: %d",
            user_id))

    return ticket
end

local resolve = function (ticket)
    if not valid_ticket(ticket) then
        logs:write("warning",
            "[services/email/ticket.lua] Некорректный тикет сброса")
        return nil, "email.ticket_invalid"
    end

    local ok, value, err = pcall(redis.command, redis, "GET", KEY_PREFIX .. ticket)

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/ticket.lua] Ошибка Redis при чтении тикета. error: %s",
                tostring(err or value)))
        return nil, "email.store_failed"
    end

    if not value then
        logs:write("warning",
            "[services/email/ticket.lua] Тикет не найден или истёк")
        return nil, "email.ticket_invalid"
    end

    local user_id = tonumber(value)

    if not user_id or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("error", string.format(
            "[services/email/ticket.lua] Некорректный user_id в тикете. user_id: %s",
                tostring(value)))
        return nil, "email.ticket_invalid"
    end

    return user_id
end

local consume = function (ticket)
    if not valid_ticket(ticket) then
        logs:write("warning",
            "[services/email/ticket.lua] Некорректный тикет для удаления")
        return nil, "email.ticket_invalid"
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", KEY_PREFIX .. ticket)

    if not ok or err then
        logs:write("error", string.format(
            "[services/email/ticket.lua] Ошибка Redis при удалении тикета. error: %s",
                tostring(err or result)))
        return nil, "email.store_failed"
    end

    return true
end

local exports = {}

exports.issue = issue
exports.resolve = resolve
exports.consume = consume

return exports