-- game/rest/ws/handlers/messages/admin/notify.lua
local logs = require("luhtp.logs")
local messages = require("rest.ws.modules.messages")
local admin_check = require("services.user.admin.check")
local admin_online = require("services.user.admin.online")

local notify = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/notify.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local user_id = data.user_id
    local text = data.text

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/notify.lua] user_id не является целым числом. admin_id: %d, user_id: %s, тип: %s",
                admin_id, tostring(user_id), type(user_id)))
        result.error = "user.id_invalid"
        return
    end

    if type(text) ~= "string" or text == "" or #text > 4000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/notify.lua] Некорректный текст уведомления. admin_id: %d, user_id: %d, размер: %s, тип: %s",
                admin_id, user_id, tostring(type(text) == "string" and #text or nil), type(text)))
        result.error = "admin.notify_text_invalid"
        return
    end

    local connections = admin_online.get_connections(user_id)
    if not connections or #connections == 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/notify.lua] Игрок не в сети, уведомление не отправлено. admin_id: %d, user_id: %d",
                admin_id, user_id))
        result.error = "admin.user_not_online"
        return
    end

    local sent, send_err = messages.send(user_id, {
        type = "admin_notify",
        data = { text = text } -- TODO: экономим gc, лишняя таблица создается
    })

    if not sent then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/notify.lua] Ошибка отправки уведомления. admin_id: %d, user_id: %d, ошибка: %s",
                admin_id, user_id, tostring(send_err)))
        result.error = "admin.notify_failed"
        return
    end

    result.data = { sent = user_id } -- TODO: экономим gc, лишняя таблица создается

    logs:write("admin", string.format(
        "[admin/notify] Администратор user_id: %d отправил уведомление игроку user_id: %d, текст: '%s'",
            admin_id, user_id, text))
end

return notify