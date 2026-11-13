-- game/rest/ws/handlers/messages/admin/login_code.lua
local logs = require("luhtp.logs")
local messages = require("rest.ws.modules.messages")
local admin_check = require("services.user.admin.check")
local admin_online = require("services.user.admin.online")
local login_codes = require("services.user.admin.login_codes")

local login_code = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    if ws.incognito then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Администратор уже в режиме инкогнито. admin_id: %d, user_id: %d",
                ws.original_user_id or 0, ws.user_id))
        result.error = "admin.already_impersonating"
        return
    end

    local code = data.code

    if type(code) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Код входа не является строкой. admin_id: %d, тип: %s",
                ws.user_id, type(code)))
        result.error = "admin.login_code_invalid"
        return
    end

    local record, consume_err = login_codes.consume(code)
    if not record then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Код входа не принят. admin_id: %d, ошибка: %s",
                ws.user_id, tostring(consume_err)))
        result.error = consume_err
        return
    end

    if record.admin_id ~= ws.user_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Код входа выдан другому администратору. admin_id: %d, владелец кода: %d, user_id: %d",
                ws.user_id, record.admin_id, record.user_id))
        result.error = "admin.access_denied"
        return
    end

    local user_id = record.user_id

    local connections = admin_online.get_connections(user_id)
    if not connections or #connections == 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Игрок не в сети, вход невозможен. admin_id: %d, user_id: %d",
                ws.user_id, user_id))
        result.error = "admin.user_not_online"
        return
    end

    local old_user_id = ws.user_id
    local username = connections[1].username or record.username

    local moved, move_err = admin_online.set_user(ws, user_id, username)
    if not moved then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/login_code.lua] Не удалось перевести соединение на игрока. admin_id: %d, user_id: %d, ошибка: %s",
                old_user_id, user_id, tostring(move_err)))
        result.error = move_err or "admin.not_online"
        return
    end

    messages.close_client(ws, old_user_id)
    messages.new_client(ws, user_id)

    ws.original_user_id = old_user_id
    ws.incognito = record.incognito ~= false

    result.data = {
        user_id = user_id,
        username = username
    }

    logs:write("admin", string.format(
        "[admin/login_code] Администратор user_id: %d вошёл на аккаунт игрока user_id: %d, режим: %s",
            old_user_id, user_id, ws.incognito and "инкогнито" or "обычный"))
end

return login_code