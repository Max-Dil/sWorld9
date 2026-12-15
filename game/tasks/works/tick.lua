-- game/tasks/works/tick.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local factory = require("services.grid.build.factory")
local recovery = require("services.grid.cell.recovery")
local tick_seconds = require("services.tick.seconds")
local energy_add = require("services.user.energy_add")
local decay = require("services.grid.decay")
local neutral_remove = require("services.grid.neutral_remove")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local bots_store_list_enabled = require("services.bots.store.list_enabled")
local bots_store_is_busy = require("services.bots.store.is_busy")
local bots_store_set_last_tick = require("services.bots.store.set_last_tick")
local bots_runner_due = require("services.bots.runner.due")
local bots_runner_spawn_run = require("services.bots.runner.spawn_run")
local telegram_notify_turn = require("services.telegram.notify.turn")

local seconds_per_minute = 60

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

local send_user_update = function (user_id)
    messages.send(user_id, ws_constants.user_get_data)
end

local run_bots = function ()
    local bots, err = bots_store_list_enabled()

    if not bots then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Не удалось получить список ботов. код: %s",
                tostring(err)))
        return
    end

    if #bots == 0 then
        return
    end

    local spawned = 0
    local skipped = 0
    local now = os.time()
    local interval_seconds = tick_seconds()

    for i = 1, #bots do
        local bot = bots[i]

        if type(bot.user_id) ~= "number" or bot.user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректная запись бота. bot_id: %s",
                    tostring(bot.id)))
        elseif bots_store_is_busy(bot.id) then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Бот занят, тик пропущен. bot_id: %d",
                    bot.id))
            skipped = skipped + 1
        elseif not bots_runner_due(bot.last_tick_at, bot.run_every, interval_seconds, now) then
            skipped = skipped + 1
        else
            local marked, mark_err = bots_store_set_last_tick(bot.id, now)

            if not marked then
                logs:write("error", string.format(
                    "[tasks/works/tick.lua] Не удалось сохранить время запуска бота, тик пропущен. bot_id: %d, код: %s",
                        bot.id, tostring(mark_err)))
                skipped = skipped + 1
            else
                bots_runner_spawn_run(bot)
                spawned = spawned + 1
            end
        end
    end

    logs:write("info", string.format(
        "[tasks/works/tick.lua] Тик ботов запущен. ботов: %d, запущено: %d, пропущено: %d",
            #bots, spawned, skipped))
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

    local decay_cells, decay_users = decay()

    if type(decay_cells) ~= "table" then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка нейтрализации клеток неактивных игроков. код: %s",
                tostring(decay_users)))
        decay_cells = {}
        decay_users = {}
    end

    local removed_cells, removed_users = neutral_remove()

    if type(removed_cells) ~= "table" then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка удаления нейтральных клеток. код: %s",
                tostring(removed_users)))
        removed_cells = {}
        removed_users = {}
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

    for i = 1, #decay_cells do
        local cell = decay_cells[i]

        if type(cell) ~= "table"
            or type(cell.x) ~= "number" or cell.x % 1 ~= 0
            or type(cell.y) ~= "number" or cell.y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректная запись нейтрализованной клетки. index: %d",
                    i))
        else
            send_cell_update(cell.x, cell.y)
            updated_cells = updated_cells + 1
        end
    end

    for i = 1, #removed_cells do
        local cell = removed_cells[i]

        if type(cell) ~= "table"
            or type(cell.x) ~= "number" or cell.x % 1 ~= 0
            or type(cell.y) ~= "number" or cell.y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[tasks/works/tick.lua] Некорректная запись удалённой нейтральной клетки. index: %d",
                    i))
        else
            messages.send_visible("cell_remove", { x = cell.x, y = cell.y })
            updated_cells = updated_cells + 1
        end
    end

    local sent_users = {}
    local updated_users = 0

    local factory_count = #factory_users
    local energy_count = factory_count + #energy_users
    local decay_count = energy_count + #decay_users
    local total_users = decay_count + #removed_users

    for i = 1, total_users do
        local user_id

        if i <= factory_count then
            user_id = factory_users[i]
        elseif i <= energy_count then
            user_id = energy_users[i - factory_count]
        elseif i <= decay_count then
            user_id = decay_users[i - energy_count]
        else
            user_id = removed_users[i - decay_count]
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

    local bots_ok, bots_err = pcall(run_bots)

    if not bots_ok then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка выполнения тика ботов: %s",
                tostring(bots_err)))
    end

    local telegram_ok, telegram_err = pcall(telegram_notify_turn)

    if not telegram_ok then
        logs:write("error", string.format(
            "[tasks/works/tick.lua] Ошибка рассылки нового хода в telegram: %s",
                tostring(telegram_err)))
    end
end

local exports = {}

local broadcast_sync = function ()
    messages.send_all({
        type = "tick_sync",
        last_move = exports.last_tick,
        move_duration = tick_seconds(),
        server_time = os.time()
    })
end

local task = make_task({
    scope = "tasks/works/tick.lua",
    interval_key = "TICK_INTERVAL_MINUTES",
    default_interval = math.floor(tick_seconds() / seconds_per_minute),
    interval_scale = seconds_per_minute,
    state_key = "TICK_STATE_PATH",
    default_state_path = "data/tick.txt",
    process = process,
    on_schedule = broadcast_sync
})

exports.init = task.init
exports.close = task.close
exports.run = process
exports.get_last_move = function ()
    return exports.last_tick
end

return exports