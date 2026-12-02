-- main/tasks/lib/loop.lua
local config = require("libs.config")
local luhtp = require("luhtp.init")
local logs = require("luhtp.logs")
local state = require("tasks.lib.state")

local make_task = function (opts)
    local task = {
        running = false,
        last_tick = 0
    }

    task.init = function (self)
        local scale = opts.interval_scale or 1
        local raw_interval = config.get_number(opts.interval_key) or opts.default_interval

        if raw_interval <= 0 or raw_interval % 1 ~= 0 then
            logs:write("warning", string.format(
                "[%s] %s некорректна, используется значение по умолчанию. значение: %s, интервал: %d сек",
                    opts.scope, opts.interval_key,
                    tostring(config.get(opts.interval_key)), opts.default_interval * scale))
            raw_interval = opts.default_interval
        end

        local interval = raw_interval * scale
        local state_path = config.get(opts.state_key) or opts.default_state_path
        local raw, exists = state.read(state_path)
        local now = os.time()
        local remaining

        if not exists then
            remaining = opts.first_wait or interval
            self.last_tick = now
            logs:write("info", string.format(
                "[%s] Файл состояния не найден, первый тик выполнится через %d сек. path: %s",
                    opts.scope, remaining, state_path))
        elseif not raw or raw <= 0 or raw % 1 ~= 0 then
            remaining = opts.first_wait or interval
            self.last_tick = now
            logs:write("warning", string.format(
                "[%s] Некорректное содержимое файла состояния, таймер сброшен. path: %s, значение: %s",
                    opts.scope, state_path, tostring(raw)))
        else
            remaining = raw + interval - now

            if remaining < 0 then
                remaining = 0
            end

            self.last_tick = raw
            logs:write("info", string.format(
                "[%s] Время последнего тика восстановлено после остановки. path: %s, время: %d, до следующего тика: %d сек",
                    opts.scope, state_path, raw, remaining))
        end

        self.interval = interval
        self.state_path = state_path
        self.deadline = now + remaining

        if opts.on_schedule then
            opts.on_schedule(self.deadline)
        end

        self.running = true

        logs:write("info", string.format(
            "[%s] Задача запущена. интервал: %d сек, до первого тика: %d сек",
                opts.scope, interval, remaining))

        luhtp.spawn(function ()
            if remaining > 0 then
                luhtp.sleep(remaining * 1000)
            end

            while self.running do
                local ok, err = pcall(opts.process)
                if not ok then
                    logs:write("error", string.format(
                        "[%s] Ошибка выполнения задачи: %s",
                            opts.scope, tostring(err)))
                end

                self.last_tick = os.time()
                state.write(state_path, self.last_tick, opts.scope)
                self.deadline = self.last_tick + interval

                if opts.on_schedule then
                    opts.on_schedule(self.deadline)
                end

                luhtp.sleep(interval * 1000)
            end
        end)
    end

    task.close = function (self)
        if not self.running then
            return
        end

        self.running = false

        local remaining = self.deadline - os.time()

        if remaining < 0 then
            remaining = 0
        end

        state.write(self.state_path, self.deadline - self.interval, opts.scope)

        logs:write("info", string.format(
            "[%s] Задача остановлена, состояние сохранено. до следующего тика: %d сек",
                opts.scope, remaining))
    end

    return task
end

return make_task