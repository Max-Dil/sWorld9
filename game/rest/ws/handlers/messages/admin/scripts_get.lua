-- game/rest/ws/handlers/messages/admin/scripts_get.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts_is_id = require("services.user.admin.scripts.is_id")
local admin_scripts_get = require("services.user.admin.scripts.get")

local scripts_get = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_get.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not admin_scripts_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_get.lua] Некорректный id скрипта. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "admin.id_invalid"
        return
    end

    local record, get_err = admin_scripts_get(id)

    if not record then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_get.lua] Не удалось получить скрипт. admin_id: %d, id: %s, ошибка: %s",
                admin_id, tostring(id), tostring(get_err)))
        result.error = get_err or "admin.script_not_found"
        return
    end

    result.data = record

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/admin/scripts_get.lua] Скрипт получен. admin_id: %d, id: %s",
            admin_id, id))
end

return scripts_get