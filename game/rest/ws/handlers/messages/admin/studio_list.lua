-- game/rest/ws/handlers/messages/admin/studio_list.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_list = require("services.studio.list")

local studio_list_handler = function (result, _, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_list.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local items, list_err = studio_list()

    if not items then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/studio_list.lua] Не удалось получить список сценариев. admin_id: %d, ошибка: %s",
                admin_id, tostring(list_err)))
        result.error = list_err or "studio.list_failed"
        return
    end

    result.data = items

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/admin/studio_list.lua] Список сценариев получен. admin_id: %d, количество: %d",
            admin_id, #items))
end

return studio_list_handler