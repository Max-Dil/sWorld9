-- game/services/ai/limiter.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local config = require("libs.config")

local scope = "services/ai/limiter.lua"

local DEFAULT_LIMIT = 4
local DEFAULT_QUEUE_TIMEOUT = 600
local POLL_MS = 100

local active = 0
local waiters = {}
local ticket_counter = 0

local max_concurrent = function ()
    local value = config.get_number("AI_MAX_CONCURRENT")

    if type(value) ~= "number" or value < 1 or value > 64 then
        return DEFAULT_LIMIT
    end

    return math.floor(value)
end

local queue_timeout = function ()
    local value = config.get_number("AI_QUEUE_TIMEOUT")

    if type(value) ~= "number" or value < 1 or value > 3600 then
        return DEFAULT_QUEUE_TIMEOUT
    end

    return value
end

local remove_waiter = function (ticket)
    for i = 1, #waiters do
        if waiters[i] == ticket then
            table.remove(waiters, i)
            return
        end
    end
end

local acquire = function ()
    local limit = max_concurrent()

    if active < limit and #waiters == 0 then
        active = active + 1
        return true
    end

    ticket_counter = ticket_counter + 1
    local ticket = ticket_counter
    waiters[#waiters + 1] = ticket

    local started = os.time()
    local deadline = started + queue_timeout()

    logs:write("info", string.format(
        "[%s] Запрос ИИ в очереди. активных: %d/%d, в очереди: %d",
            scope, active, limit, #waiters))

    while true do
        limit = max_concurrent()

        if waiters[1] == ticket and active < limit then
            table.remove(waiters, 1)
            active = active + 1

            logs:write("info", string.format(
                "[%s] Запрос ИИ получил слот. ожидал: %d сек, активных: %d/%d, в очереди: %d",
                    scope, os.time() - started, active, limit, #waiters))

            return true
        end

        if os.time() >= deadline then
            remove_waiter(ticket)

            logs:write("warning", string.format(
                "[%s] Таймаут ожидания очереди ИИ. ожидал: %d сек", scope, os.time() - started))

            return nil, "ai.queue_timeout"
        end

        luhtp.sleep(POLL_MS)
    end
end

local release = function ()
    if active > 0 then
        active = active - 1
    end
end

local stats = function ()
    return { active = active, queued = #waiters, limit = max_concurrent() }
end

local exports = {}

exports.acquire = acquire
exports.release = release
exports.stats = stats

return exports