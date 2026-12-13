-- game/rest/ws/handlers/messages/admin/bots_run.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_get = require("services.bots.store.get")
local bots_store_is_busy = require("services.bots.store.is_busy")
local bots_store_set_last_tick = require("services.bots.store.set_last_tick")
local bots_runner_spawn_run = require("services.bots.runner.spawn_run")

local bots_run = function(result, data, ws)
    if type(data) ~= "table" then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Некорректный тип data. Тип: %s",
                type(data)))
        result.error = "common.data_invalid"
        return
    end

    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Доступ запрещён. user_id: %s",
                tostring(ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Некорректный id бота. admin_id: %d, id: %s, Тип: %s",
                admin_id, tostring(data.id), type(data.id)))
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store_get(data.id)

    if not bot then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Бот не найден. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(bot_err)))
        result.error = bot_err or "bots.not_found"
        return
    end

    if bots_store_is_busy(bot.id) then
        logs:write("warning",
            string.format(
                "[rest/ws/handlers/messages/admin/bots_run.lua] Бот уже выполняет тик. admin_id: %d, bot_id: %d",
                admin_id, bot.id))
        result.error = "bots.busy"
        return
    end

    local marked, mark_err = bots_store_set_last_tick(bot.id, os.time())

    if not marked then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Не удалось сохранить время запуска бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, bot.id, tostring(mark_err)))
        result.error = mark_err or "bots.run_failed"
        return
    end

    local spawned, spawn_err = bots_runner_spawn_run(bot)

    if not spawned then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Не удалось запустить тик бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, bot.id, tostring(spawn_err)))
        result.error = spawn_err or "bots.run_failed"
        return
    end

    logs:write("admin",
        string.format("[rest/ws/handlers/messages/admin/bots_run.lua] Администратор запустил тик бота вручную. admin_id: %d, bot_id: %d, user_id: %d",
            admin_id, bot.id, bot.user_id))
end

return bots_run