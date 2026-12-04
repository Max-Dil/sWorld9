-- game/rest/ws/handlers/messages/admin/bots_list.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_list = require("services.bots.store.list")
local bots_store_is_busy = require("services.bots.store.is_busy")
local bots_modules = require("services.bots.modules.init")

local bots_list = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local page = data.page
    local limit = data.limit
    local query = data.query

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Некорректный номер страницы. admin_id: %d, page: %s",
                admin_id, tostring(page)))
        result.error = "admin.page_invalid"
        return
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Некорректный лимит страницы. admin_id: %d, limit: %s",
                admin_id, tostring(limit)))
        result.error = "admin.limit_invalid"
        return
    end

    if query ~= nil and type(query) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Некорректный поисковый запрос. admin_id: %d, тип: %s",
                admin_id, type(query)))
        result.error = "admin.query_invalid"
        return
    end

    local bots, list_err = bots_store_list(page, limit, query)

    if not bots then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_list.lua] Не удалось получить список ботов. admin_id: %d, ошибка: %s",
                admin_id, tostring(list_err)))
        result.error = list_err or "admin.bots_list_failed"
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
        "[rest/ws/handlers/messages/admin/bots_list.lua] Администратор user_id: %d запросил список ботов. страница: %d, лимит: %d, поиск: '%s', всего: %d",
            admin_id, bots.page, bots.limit, tostring(query or ""), bots.total))
end

return bots_list