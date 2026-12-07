-- game/rest/ws/handlers/messages/admin/studio_delete.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local studio_remove = require("services.studio.remove")

local studio_delete_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_delete.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_delete.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local removed, remove_err = studio_remove(id)

    if not removed then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_delete.lua] Не удалось удалить сценарий. admin_id: %d, id: %d, ошибка: %s",
                admin_id, id, tostring(remove_err)))
        result.error = remove_err or "studio.delete_failed"
        return
    end

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/studio_delete.lua] Администратор user_id: %d удалил сценарий. id: %d",
            admin_id, id))
end

return studio_delete_handler