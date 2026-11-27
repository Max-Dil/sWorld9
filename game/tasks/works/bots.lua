-- game/tasks/works/bots.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local config = require("libs.config")
local state = require("tasks.lib.state")
local delay = require("services.grid.delay")
local bots_store = require("services.bots.store")
local bots_runner = require("services.bots.runner")

local scope = "tasks/works/bots.lua"

local running = true

local read_tick_time = function ()
    local path = config.get("TICK_STATE_PATH") or "data/tick.txt"
    local raw, exists = state.read(path)

    if not exists or type(raw) ~= "number" or raw <= 0 then
        return nil
    end

    return raw
end

local seconds_to_midpoint = function ()
    local interval = delay.seconds()
    local half = math.floor(interval / 2)
    local tick_time = read_tick_time()
    local now = os.time()

    if not tick_time then
        return half
    end

    local elapsed = now - tick_time

    if elapsed < half then
        return half - elapsed
    end

    local passed = math.floor((elapsed - half) / interval) + 1

    return half + passed * interval - elapsed
end

local wait_all = function (bot_ids)
    local deadline = os.time() + 900

    while os.time() < deadline do
        local any = false

        for i = 1, #bot_ids do
            if bots_store.is_busy(bot_ids[i]) then
                any = true
                break
            end
        end

        if not any then
            return
        end

        luhtp.sleep(1000)
    end

    logs:write("warning",
        string.format("[%s] Ожидание тика ботов превысило таймаут", scope))
end

local process = function ()
    local bots, err = bots_store.list_enabled()

    if not bots then
        logs:write("error", string.format(
            "[%s] Не удалось получить список ботов. код: %s", scope, tostring(err)))
        return
    end

    if #bots == 0 then
        return
    end

    local spawned = 0
    local spawned_ids = {}

    for i = 1, #bots do
        local bot = bots[i]

        if type(bot.user_id) ~= "number" or bot.user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[%s] Некорректная запись бота. bot_id: %s", scope, tostring(bot.id)))
        elseif bots_store.is_busy(bot.id) then
            logs:write("warning", string.format(
                "[%s] Бот занят, тик пропущен. bot_id: %d", scope, bot.id))
        else
            bots_runner.spawn_run(bot)
            spawned = spawned + 1
            spawned_ids[spawned] = bot.id
        end
    end

    logs:write("info", string.format(
        "[%s] Тик ботов запущен. ботов: %d, запущено: %d", scope, #bots, spawned))

    wait_all(spawned_ids)

    logs:write("info", string.format(
        "[%s] Тик ботов завершён. запущено: %d", scope, spawned))
end

local loop = function ()
    while running do
        local wait = seconds_to_midpoint()

        if wait > 0 then
            luhtp.sleep(wait * 1000)
        end

        if not running then
            return
        end

        local ok, err = pcall(process)

        if not ok then
            logs:write("error", string.format(
                "[%s] Ошибка выполнения тика ботов: %s", scope, tostring(err)))
        end
    end
end

local init = function ()
    running = true

    logs:write("info", string.format(
        "[%s] Задача ботов запущена. до первого тика: %d сек", scope, seconds_to_midpoint()))

    luhtp.spawn(loop)
end

local close = function ()
    running = false

    logs:write("info", string.format("[%s] Задача ботов остановлена", scope))
end

local exports = {}

exports.init = init
exports.close = close

return exports