-- game/tasks/works/build_unlocks.lua
local config = require("libs.config")
local luhtp = require("luhtp.init")
local logs = require("luhtp.logs")
local build_locks = require("services.grid.build.locks")
local build_unlock = require("services.grid.build.unlock")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local default_interval = 60
local default_state_path = "data/build_unlocks.txt"

local read_state = function (path)
    local file = io.open(path, "r")
    if not file then
        return nil, false
    end

    local content = file:read("*a")
    file:close()

    return tonumber(content), true
end

local write_state = function (path, seconds)
    local file = io.open(path, "w")
    if not file then
        logs:write("error", string.format(
            "[tasks/works/build_unlocks.lua] Не удалось открыть файл таймера на запись. path: %s",
                tostring(path)))
        return
    end

    file:write(tostring(seconds))
    file:close()

    logs:write("info", string.format(
        "[tasks/works/build_unlocks.lua] Таймер сохранён. path: %s, секунд: %d",
            tostring(path), seconds))
end

local process = function ()
    local locks, err = build_locks()
    if not locks then
        logs:write("error", string.format(
            "[tasks/works/build_unlocks.lua] Не удалось получить блокировки зданий. код: %s",
                tostring(err)))
        return
    end

    local now = os.time()
    local unlocked = 0

    for i = 1, #locks do
        local row = locks[i]

        if type(row) ~= "table"
            or type(row.x) ~= "number" or row.x % 1 ~= 0
            or type(row.y) ~= "number" or row.y % 1 ~= 0
            or type(row.build_timer) ~= "number" then
            logs:write("warning", string.format(
                "[tasks/works/build_unlocks.lua] Некорректная запись блокировки здания. x: %s, y: %s, build_timer: %s",
                    tostring(type(row) == "table" and row.x or nil), tostring(type(row) == "table" and row.y or nil), tostring(type(row) == "table" and row.build_timer or nil)))
        elseif row.build_timer <= now then
            local ok, unlock_err = build_unlock(row.x, row.y)
            if not ok then
                logs:write("error", string.format(
                    "[tasks/works/build_unlocks.lua] Не удалось снять блокировку здания. x: %d, y: %d, код: %s",
                        row.x, row.y, tostring(unlock_err)))
            else
                unlocked = unlocked + 1

                local cell = grid_get(row.x, row.y)
                if cell then
                    messages.send_visible("cell_update", cell, row.x, row.y)
                end

                logs:write("info", string.format(
                    "[tasks/works/build_unlocks.lua] Время блокировки здания истекло, блокировка снята. x: %d, y: %d, build_timer: %d",
                        row.x, row.y, row.build_timer))
            end
        end
    end

    logs:write("info", string.format(
        "[tasks/works/build_unlocks.lua] Проверка блокировок зданий завершена. всего: %d, снято: %d",
            #locks, unlocked))
end

local init = function (self)
    local interval = config.get_number("BUILD_UNLOCK_INTERVAL_SEC") or default_interval

    if interval <= 0 or interval % 1 ~= 0 then
        logs:write("warning", string.format(
            "[tasks/works/build_unlocks.lua] BUILD_UNLOCK_INTERVAL_SEC некорректна, используется значение по умолчанию. значение: %s, интервал: %d",
                tostring(config.get("BUILD_UNLOCK_INTERVAL_SEC")), default_interval))
        interval = default_interval
    end

    local state_path = config.get("BUILD_UNLOCK_STATE_PATH") or default_state_path
    local raw, exists = read_state(state_path)
    local remaining

    if not exists then
        remaining = 0
        logs:write("info", string.format(
            "[tasks/works/build_unlocks.lua] Файл таймера не найден, первый тик выполнится сразу. path: %s",
                state_path))
    elseif not raw or raw < 0 or raw % 1 ~= 0 then
        remaining = 0
        logs:write("warning", string.format(
            "[tasks/works/build_unlocks.lua] Некорректное содержимое файла таймера, таймер сброшен. path: %s, значение: %s",
                state_path, tostring(raw)))
    else
        remaining = raw
        logs:write("info", string.format(
            "[tasks/works/build_unlocks.lua] Таймер восстановлен после остановки. path: %s, секунд: %d",
                state_path, remaining))
    end

    self.interval = interval
    self.state_path = state_path
    self.deadline = os.time() + remaining
    self.running = true

    logs:write("info", string.format(
        "[tasks/works/build_unlocks.lua] Задача запущена. интервал: %d сек, до первого тика: %d сек",
            self.interval, remaining))

    luhtp.spawn(function ()
        if remaining > 0 then
            luhtp.sleep(remaining * 1000)
        end

        while self.running do
            local ok, err = pcall(process)
            if not ok then
                logs:write("error", string.format(
                    "[tasks/works/build_unlocks.lua] Ошибка выполнения задачи: %s",
                        tostring(err)))
            end

            write_state(self.state_path, self.interval)
            self.deadline = os.time() + self.interval

            luhtp.sleep(self.interval * 1000)
        end
    end)
end

local close = function (self)
    if not self.running then
        return
    end

    self.running = false

    local remaining = 0

    if self.deadline then
        remaining = self.deadline - os.time()
    end

    if remaining < 0 then
        remaining = 0
    end

    write_state(self.state_path, remaining)

    logs:write("info", string.format(
        "[tasks/works/build_unlocks.lua] Задача остановлена, остаток таймера сохранён. до следующего тика: %d сек",
            remaining))
end

local exports = {}

exports.init = init
exports.close = close

return exports