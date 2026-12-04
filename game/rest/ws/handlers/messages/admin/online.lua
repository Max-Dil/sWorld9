-- game/rest/ws/handlers/messages/admin/online.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_list = require("services.user.admin.list")

local online = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/online.lua] Доступ запрещён. user_id: %s",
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
            "[rest/ws/handlers/messages/admin/online.lua] Некорректный номер страницы. admin_id: %d, page: %s",
                admin_id, tostring(page)))
        result.error = "admin.page_invalid"
        return
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/online.lua] Некорректный лимит страницы. admin_id: %d, limit: %s",
                admin_id, tostring(limit)))
        result.error = "admin.limit_invalid"
        return
    end

    if query ~= nil and (type(query) ~= "string" or #query > 64) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/online.lua] Некорректная строка поиска. admin_id: %d, размер: %s, тип: %s",
                admin_id, tostring(type(query) == "string" and #query or nil), type(query)))
        result.error = "admin.query_invalid"
        return
    end

    local users, list_err = admin_list(page, limit, query)
    if not users then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/online.lua] Не удалось получить список активных пользователей. admin_id: %d, ошибка: %s",
                admin_id, tostring(list_err)))
        result.error = list_err or "admin.online_failed"
        return
    end

    users.admin_username = ws.username

    result.data = users

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/online.lua] Администратор user_id: %d запросил список активных пользователей. страница: %d, лимит: %d, поиск: '%s', найдено: %d, онлайн: %d",
            admin_id, users.page, users.limit, tostring(query or ""), users.total, users.count))
end

return online