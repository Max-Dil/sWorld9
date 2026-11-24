-- game/rest/ws/handlers/messages/admin/kick.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_kick = require("services.user.admin.kick")

local kick = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/kick.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local user_id = data.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/kick.lua] user_id не является целым числом. admin_id: %d, user_id: %s, тип: %s",
                admin_id, tostring(user_id), type(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local done, kick_err = admin_kick(user_id)
    if not done then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/kick.lua] Не удалось выкинуть игрока. admin_id: %d, user_id: %d, ошибка: %s",
                admin_id, user_id, tostring(kick_err)))
        result.error = kick_err
        return
    end

    result.data = { kicked = user_id } -- TODO: экономия gc, пусть возращает одно значение без таблицы

    logs:write("admin", string.format(
        "[admin/kick] Администратор user_id: %d выкинул игрока user_id: %d в main сервис",
            admin_id, user_id))
end

return kick