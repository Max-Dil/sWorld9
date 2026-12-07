-- game/rest/ws/handlers/messages/admin/studio_steps.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local studio_steps = require("services.studio.steps")

local studio_steps_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_steps.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_steps.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local offset = data.offset

    if offset ~= nil and (type(offset) ~= "number" or offset % 1 ~= 0 or offset < 0) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_steps.lua] Некорректное смещение шагов. admin_id: %d, offset: %s",
                admin_id, tostring(offset)))
        result.error = "studio.offset_invalid"
        return
    end

    local limit = data.limit

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_steps.lua] Некорректный лимит шагов. admin_id: %d, limit: %s",
                admin_id, tostring(limit)))
        result.error = "studio.limit_invalid"
        return
    end

    local page, steps_err = studio_steps(id, offset, limit)

    if not page then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_steps.lua] Не удалось получить шаги таймлайна. admin_id: %d, id: %d, ошибка: %s",
                admin_id, id, tostring(steps_err)))
        result.error = steps_err or "studio.steps_failed"
        return
    end

    result.data = page

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/admin/studio_steps.lua] Шаги таймлайна получены. admin_id: %d, id: %d, offset: %d, лимит: %d, выдано: %d, всего: %d",
            admin_id, id, page.offset, page.limit, #page.steps, page.total))
end

return studio_steps_handler