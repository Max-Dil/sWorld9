-- game/rest/ws/handlers/messages/admin/bots_list.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_list = require("services.bots.store.list")
local bots_store_is_busy = require("services.bots.store.is_busy")
local bots_modules = require("services.bots.modules.init")

local list = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local bots, list_err = bots_store_list(data.page, data.limit, data.query)

    if not bots then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Не удалось получить список ботов. admin_id: %d, ошибка: %s",
                admin_id, tostring(list_err)))
        result.error = list_err
        return
    end

    for i = 1, #bots.bots do
        local bot = bots.bots[i]
        bot.busy = bots_store_is_busy(bot.id)
        bot.enabled = bot.enabled == 1
        bot.modules = bots_modules.display(bots_modules.decode(bot.modules))
    end

    result.data = bots

    logs:write("admin", string.format(
        "[admin/bots_list] Администратор user_id: %d запросил список ботов. страница: %d, лимит: %d, поиск: '%s', всего: %d",
            admin_id, bots.page, bots.limit, tostring(data.query or ""), bots.total))
end

return list