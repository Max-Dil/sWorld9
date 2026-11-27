-- game/rest/ws/handlers/messages/admin/bots_run.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store = require("services.bots.store")
local bots_runner = require("services.bots.runner")

local run = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_run.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store.get(data.id)

    if not bot then
        result.error = bot_err
        return
    end

    if bots_store.is_busy(bot.id) then
        result.error = "bots.busy"
        return
    end

    bots_runner.spawn_run(bot)

    result.data = { id = bot.id, started = true }

    logs:write("admin", string.format(
        "[admin/bots_run] Администратор user_id: %d запустил тик бота вручную. bot_id: %d, user_id: %d",
            admin_id, bot.id, bot.user_id))
end

return run