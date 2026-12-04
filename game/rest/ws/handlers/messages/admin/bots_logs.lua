-- game/rest/ws/handlers/messages/admin/bots_logs.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_get = require("services.bots.store.get")
local bots_store_logs_list = require("services.bots.store.logs_list")

local bots_logs = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local page = data.page
    local limit = data.limit

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Некорректный номер страницы. admin_id: %d, page: %s",
                admin_id, tostring(page)))
        result.error = "admin.page_invalid"
        return
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Некорректный лимит страницы. admin_id: %d, limit: %s",
                admin_id, tostring(limit)))
        result.error = "admin.limit_invalid"
        return
    end

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Некорректный id бота. admin_id: %d, bot_id: %s",
                admin_id, tostring(data.id)))
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store_get(data.id)

    if not bot then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Бот не найден. admin_id: %d, bot_id: %s, ошибка: %s",
                admin_id, tostring(data.id), tostring(bot_err)))
        result.error = bot_err or "bots.not_found"
        return
    end

    local entries, list_err = bots_store_logs_list(data.id, page, limit)

    if not entries then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Не удалось получить логи бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(list_err)))
        result.error = list_err or "admin.bots_logs_failed"
        return
    end

    result.data = entries

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/bots_logs.lua] Администратор user_id: %d запросил логи бота. bot_id: %d, страница: %d, всего: %d",
            admin_id, data.id, entries.page, entries.total))
end

return bots_logs