-- game/rest/ws/handlers/messages/admin/bots_delete.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_delete = require("services.bots.delete")

local delete = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_delete.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data) ~= "table" or type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_delete.lua] Некорректный id бота. admin_id: %s, id: %s",
                tostring(admin_id), tostring(type(data) == "table" and data.id or nil)))
        result.error = "bots.id_invalid"
        return
    end

    local ok_delete, delete_err = bots_delete(data.id)

    if not ok_delete then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/admin/bots_delete.lua] Не удалось удалить бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(delete_err)))
        result.error = delete_err or "bots.delete_failed"
        return
    end

    logs:write("admin",
        string.format("[rest/ws/handlers/messages/admin/bots_delete.lua] Администратор удалил бота. admin_id: %d, bot_id: %d",
            admin_id, data.id))
end

return delete