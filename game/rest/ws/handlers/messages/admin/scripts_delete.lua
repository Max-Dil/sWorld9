-- game/rest/ws/handlers/messages/admin/scripts_delete.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts_is_id = require("services.user.admin.scripts.is_id")
local admin_scripts_remove = require("services.user.admin.scripts.remove")

local scripts_delete = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_delete.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not admin_scripts_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_delete.lua] Некорректный id скрипта. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "admin.id_invalid"
        return
    end

    local removed, remove_err = admin_scripts_remove(id)
    if not removed then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_delete.lua] Не удалось удалить скрипт. admin_id: %d, id: %s, ошибка: %s",
                admin_id, id, tostring(remove_err)))
        result.error = remove_err or "admin.delete_failed"
        return
    end

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/scripts_delete.lua] Администратор user_id: %d удалил скрипт. id: %s",
            admin_id, id))
end

return scripts_delete