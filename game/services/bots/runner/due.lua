-- game/services/bots/runner/due.lua
local logs = require("luhtp.logs")
local store_constants = require("services.bots.store.constants")

local due = function (last_tick_at, run_every, interval_seconds, now)
    if type(run_every) ~= "number" or run_every % 1 ~= 0
        or run_every < 1 or run_every > store_constants.max_run_every then
        logs:write("warning",
            string.format("[services/bots/runner/due.lua] Некорректная частота запуска бота, используется каждый тик. run_every: %s",
                tostring(run_every)))
        run_every = 1
    end

    if type(interval_seconds) ~= "number" or interval_seconds % 1 ~= 0 or interval_seconds <= 0 then
        logs:write("warning",
            string.format("[services/bots/runner/due.lua] Некорректный интервал тика, бот запускается. interval: %s",
                tostring(interval_seconds)))
        return true
    end

    if type(now) ~= "number" or now % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/runner/due.lua] Некорректное текущее время, бот запускается. now: %s",
                tostring(now)))
        return true
    end

    if type(last_tick_at) ~= "number" or last_tick_at % 1 ~= 0 or last_tick_at <= 0 then
        return true
    end

    if run_every == 1 then
        return true
    end

    local threshold = run_every * interval_seconds - math.floor(interval_seconds / 2)

    return now - last_tick_at >= threshold
end

return due