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

    local users, list_err = admin_list(data.page, data.limit, data.query)
    if not users then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/online.lua] Не удалось получить список активных пользователей. admin_id: %d, ошибка: %s",
                admin_id, tostring(list_err)))
        result.error = list_err
        return
    end

    users.admin_username = ws.username

    result.data = users

    logs:write("admin", string.format(
        "[admin/online] Администратор user_id: %d запросил список активных пользователей. страница: %d, лимит: %d, поиск: '%s', найдено: %d, онлайн: %d",
            admin_id, users.page, users.limit, tostring(data.query or ""), users.total, users.count))
end

return online