-- game/rest/ws/handlers/messages/admin/scripts_get.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts = require("services.user.admin.scripts")

local scripts_get = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_get.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local id = data.id
    local record, get_err = admin_scripts.get(id)

    if not record then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_get.lua] Не удалось получить скрипт. id: %s, ошибка: %s",
                tostring(id), tostring(get_err)))
        result.error = get_err
        return
    end

    result.data = {
        script = record
    } -- TODO: экономим gc, лишняя таблица создается
end

return scripts_get