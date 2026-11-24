-- game/rest/ws/handlers/messages/admin/login_as.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_online = require("services.user.admin.online")
local login_codes = require("services.user.admin.login_codes")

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

    local username = connections[1].username
    local incognito = data.incognito

    if incognito == nil then
        incognito = true
    elseif type(incognito) ~= "boolean" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Режим инкогнито не является булевым значением. admin_id: %d, тип: %s",
                ws.user_id, type(incognito)))
        result.error = "admin.incognito_invalid"
        return
    end

    local code, code_err = login_codes.issue(ws.user_id, user_id, username, incognito)
    if not code then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/login_as.lua] Не удалось создать код входа. admin_id: %d, user_id: %d, ошибка: %s",
                ws.user_id, user_id, tostring(code_err)))
        result.error = code_err
        return
    end

    result.data = {
        user_id = user_id,
        username = username,
        code = code
    } -- TODO: экономия gc, просто возращаем код без таблицы, админ и так знает и имя и id игрока

    logs:write("admin", string.format(
        "[admin/login_as] Администратор user_id: %d запросил вход на аккаунт игрока user_id: %d, выдан код входа, режим: %s",
            ws.user_id, user_id, incognito and "инкогнито" or "обычный"))
end

return login_as