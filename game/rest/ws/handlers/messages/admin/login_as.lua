-- game/rest/ws/handlers/messages/admin/login_as.lua
local logs = require("luhtp.logs")
local messages = require("rest.ws.modules.messages")
local admin_check = require("services.user.admin.check")
local admin_online = require("services.user.admin.online")

local login_as = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    if ws.incognito then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Администратор уже в режиме инкогнито. admin_id: %d, user_id: %d",
                ws.original_user_id or 0, ws.user_id))
        result.error = "admin.already_impersonating"
        return
    end

    local user_id = data.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] user_id не является целым числом. admin_id: %d, user_id: %s, тип: %s",
                ws.user_id, tostring(user_id), type(user_id)))
        result.error = "user.id_invalid"
        return
    end

    if user_id == ws.user_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Попытка входа на свой аккаунт. admin_id: %d",
                ws.user_id))
        result.error = "admin.login_as_self"
        return
    end

    local connections = admin_online.get_connections(user_id)
    if not connections or #connections == 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Игрок не в сети, вход невозможен. admin_id: %d, user_id: %d",
                ws.user_id, user_id))
        result.error = "admin.user_not_online"
        return
    end

    local old_user_id = ws.user_id
    local username = connections[1].username

    local moved, move_err = admin_online.set_user(ws, user_id, username)
    if not moved then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Не удалось перевести соединение на игрока. admin_id: %d, user_id: %d, ошибка: %s",
                old_user_id, user_id, tostring(move_err)))
        result.error = move_err or "admin.not_online"
        return
    end

    messages.close_client(ws, old_user_id)
    messages.new_client(ws, user_id)

    ws.original_user_id = old_user_id
    ws.incognito = true

    result.data = {
        user_id = user_id,
        username = username
    }

    logs:write("admin", string.format(
        "[admin/login_as] Администратор user_id: %d вошёл на аккаунт игрока user_id: %d в режиме инкогнито",
            old_user_id, user_id))
end

return login_as