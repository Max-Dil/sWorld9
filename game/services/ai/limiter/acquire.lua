-- game/services/ai/limiter/acquire.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local config = require("libs.config")
local constants = require("services.ai.limiter.constants")
local states_ai_limiter = require("states.ai.limiter")
local ai_limiter_get_max_concurrent = require("services.ai.limiter.get_max_concurrent")

local acquire = function ()
    local limit = ai_limiter_get_max_concurrent()
    local waiters = states_ai_limiter.waiters

    if states_ai_limiter.active < limit and #waiters == 0 then
        states_ai_limiter.active = states_ai_limiter.active + 1
        return true
    end

    states_ai_limiter.ticket_counter = states_ai_limiter.ticket_counter + 1
    local ticket = states_ai_limiter.ticket_counter
    waiters[#waiters + 1] = ticket

    local timeout = config.get_number("AI_QUEUE_TIMEOUT")
    if type(timeout) ~= "number" or timeout < constants.min_queue_timeout or timeout > constants.max_queue_timeout then
        timeout = constants.default_queue_timeout
    end

    local started = os.time()
    local deadline = started + timeout

    logs:write("info",
        string.format("[services/ai/limiter/acquire.lua] Запрос ИИ в очереди. активных: %d/%d, в очереди: %d",
            states_ai_limiter.active, limit, #waiters))

    while true do
        limit = ai_limiter_get_max_concurrent()

        if waiters[1] == ticket and states_ai_limiter.active < limit then
            table.remove(waiters, 1)
            states_ai_limiter.active = states_ai_limiter.active + 1

            logs:write("info",
                string.format("[services/ai/limiter/acquire.lua] Запрос ИИ получил слот. ожидал: %d сек, активных: %d/%d, в очереди: %d",
                    os.time() - started, states_ai_limiter.active, limit, #waiters))

            return true
        end

        if os.time() >= deadline then
            for i = 1, #waiters do
                if waiters[i] == ticket then
                    table.remove(waiters, i)
                    break
                end
            end

            logs:write("warning",
                string.format("[services/ai/limiter/acquire.lua] Таймаут ожидания очереди ИИ. ожидал: %d сек",
                    os.time() - started))

            return nil, "ai.queue_timeout"
        end

        luhtp.sleep(constants.poll_ms)
    end
end

return acquire