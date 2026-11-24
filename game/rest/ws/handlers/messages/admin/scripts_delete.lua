-- game/rest/ws/handlers/messages/admin/scripts_delete.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts = require("services.user.admin.scripts")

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

    if not admin_scripts.is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_delete.lua] Некорректный id скрипта. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "admin.id_invalid"
        return
    end

    local removed, remove_err = admin_scripts.remove(id)
    if not removed then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_delete.lua] Не удалось удалить скрипт. admin_id: %d, id: %s, ошибка: %s",
                admin_id, id, tostring(remove_err)))
        result.error = remove_err
        return
    end

    result.data = {
        id = id
    } -- TODO: экономим gc, лишняя таблица создается

    logs:write("admin", string.format(
        "[admin/scripts_delete] Администратор user_id: %d удалил скрипт. id: %s",
            admin_id, id))
end

return scripts_delete