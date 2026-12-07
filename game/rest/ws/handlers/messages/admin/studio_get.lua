-- game/rest/ws/handlers/messages/admin/studio_get.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local studio_get = require("services.studio.get")

local studio_get_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_get.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_get.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local record, get_err = studio_get(id)

    if not record then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_get.lua] Не удалось получить сценарий. admin_id: %d, id: %d, ошибка: %s",
                admin_id, id, tostring(get_err)))
        result.error = get_err or "studio.scenario_not_found"
        return
    end

    result.data = record

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/admin/studio_get.lua] Сценарий получен. admin_id: %d, id: %d, название: '%s'",
            admin_id, id, record.name))
end

return studio_get_handler