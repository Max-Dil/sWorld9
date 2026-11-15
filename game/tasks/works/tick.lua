-- game/tasks/works/tick.lua
local config = require("libs.config")
local luhtp = require("luhtp.init")
local logs = require("luhtp.logs")
local factory = require("services.grid.build.factory")
local recovery = require("services.grid.cell.recovery")
local energy_add = require("services.user.energy_add")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local default_move_hours = 2
local default_state_path = "data/tick.txt"
local seconds_per_hour = 3600

local last_move = os.time()

local read_state = function (path)
    local file = io.open(path, "r")
    if not file then
        return nil, false
    end

    local content = file:read("*a")
    file:close()

    return tonumber(content), true
end

local write_state = function (path, tick_time)
    local file = io.open(path, "w")
    if not file then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Не удалось открыть файл состояния на запись. path: %s",
                tostring(path)))
        return
    end

    file:write(tostring(tick_time))
    file:close()

    logs:write("info", string.format(
        "[tasks/works/tick.lua] Время тика сохранено. path: %s, время: %d",
            tostring(path), tick_time))
end

local send_cell_update = function (x, y)
    local cell, err = grid_get(x, y)
    if not cell then
        logs:write("warning", string.format(
            "[tasks/works/tick.lua] Не удалось получить клетку для рассылки. x: %d, y: %d, код: %s",
                x, y, tostring(err)))
        return
    end

    messages.send_visible("cell_update", cell, x, y)
end

local USER_GET_DATA = { type = "user_get_data" }

local send_user_update = function (user_id)
    messages.send(user_id, USER_GET_DATA)
end

local process = function ()
    local factory_cells, factory_users = factory()

    if type(factory_cells) ~= "table" then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка добычи ресурсов. код: %s",
                tostring(factory_users)))
        factory_cells = {}
        factory_users = {}
    end

    local recovered_cells, recovery_err = recovery()

    if type(recovered_cells) ~= "table" then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка восстановления месторождений. код: %s",
                tostring(recovery_err)))
        recovered_cells = {}
    end

    local energy_users, energy_err = energy_add()

    if type(energy_users) ~= "table" then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка начисления энергии. код: %s",
                tostring(energy_err)))
        energy_users = {}
    end

    local updated_cells = 0

    for i = 1, #factory_cells do
        local cell = factory_cells[i]

        if type(cell) ~= "table"
            or type(cell.x) ~= "number" or cell.x % 1 ~= 0
            or type(cell.y) ~= "number" or cell.y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректная запись изменённой клетки добычи. index: %d",
                    i))
        else
            send_cell_update(cell.x, cell.y)
            updated_cells = updated_cells + 1
        end
    end

    for i = 1, #recovered_cells do
        local cell = recovered_cells[i]

        if type(cell) ~= "table"
            or type(cell.x) ~= "number" or cell.x % 1 ~= 0
            or type(cell.y) ~= "number" or cell.y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректная запись восстановленной клетки. index: %d",
                    i))
        else
            send_cell_update(cell.x, cell.y)
            updated_cells = updated_cells + 1
        end
    end

    local sent_users = {}
    local updated_users = 0

    for i = 1, #factory_users + #energy_users do
        local user_id

        if i <= #factory_users then
            user_id = factory_users[i]
        else
            user_id = energy_users[i - #factory_users]
        end

        if type(user_id) ~= "number" or user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректный id изменённого игрока. index: %d",
                    i))
        elseif not sent_users[user_id] then
            sent_users[user_id] = true
            send_user_update(user_id)
            updated_users = updated_users + 1
        end
    end

    logs:write("info", string.format(
        "[tasks/works/tick.lua] Тик выполнен. клеток обновлено: %d, игроков обновлено: %d",
            updated_cells, updated_users))
end

local init = function (self)
    local hours = config.get_number("MOVE_DELAY_HOURS") or default_move_hours

    if hours <= 0 or hours % 1 ~= 0 then
        logs:write("warning", string.format(
            "[tasks/works/tick.lua] MOVE_DELAY_HOURS некорректна, используется значение по умолчанию. значение: %s, часы: %d",
                tostring(config.get("MOVE_DELAY_HOURS")), default_move_hours))
        hours = default_move_hours
    end

    local interval = hours * seconds_per_hour
    local state_path = config.get("TICK_STATE_PATH") or default_state_path
    local raw, exists = read_state(state_path)

    if not exists then
        last_move = os.time()
        logs:write("info", string.format(
            "[tasks/works/tick.lua] Файл состояния не найден, временем последнего тика принято текущее. path: %s",
                state_path))
    elseif not raw or raw <= 0 or raw % 1 ~= 0 then
        last_move = os.time()
        logs:write("warning", string.format(
            "[tasks/works/tick.lua] Некорректное содержимое файла состояния, время последнего тика сброшено. path: %s, значение: %s",
                state_path, tostring(raw)))
    else
        last_move = raw
        logs:write("info", string.format(
            "[tasks/works/tick.lua] Время последнего тика восстановлено после остановки. path: %s, время: %d",
                state_path, last_move))
    end

    local remaining = last_move + interval - os.time()

    if remaining < 0 then
        remaining = 0
    end

    self.interval = interval
    self.state_path = state_path
    self.deadline = os.time() + remaining
    self.running = true

    logs:write("info", string.format(
        "[tasks/works/tick.lua] Задача запущена. интервал: %d сек, до тика: %d сек",
            self.interval, remaining))

    luhtp.spawn(function ()
        if remaining > 0 then
            luhtp.sleep(remaining * 1000)
        end

        while self.running do
            last_move = os.time()

            local ok, err = pcall(process)
            if not ok then
                logs:write("error", string.format(
                    "[tasks/works/tick.lua] Ошибка выполнения тика: %s",
                        tostring(err)))
            end

            write_state(self.state_path, last_move)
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

    write_state(self.state_path, last_move)

    logs:write("info",
        "[tasks/works/tick.lua] Задача остановлена, время последнего тика сохранено")
end

local get_last_move = function ()
    return last_move
end

local exports = {}

exports.init = init
exports.close = close
exports.get_last_move = get_last_move

return exports