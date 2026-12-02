-- game/rest/ws/handlers/messages/admin/bots_logs.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_get = require("services.bots.store.get")
local bots_store_logs_list = require("services.bots.store.logs_list")

local logs_handler = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store_get(data.id)

    if not bot then
        result.error = bot_err
        return
    end

    local entries, list_err = bots_store_logs_list(data.id, data.page, data.limit)

    if not entries then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_logs.lua] Не удалось получить логи бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(list_err)))
        result.error = list_err
        return
    end

    result.data = entries

    logs:write("admin", string.format(
        "[admin/bots_logs] Администратор user_id: %d запросил логи бота. bot_id: %d, страница: %d, всего: %d",
            admin_id, data.id, entries.page, entries.total))
end

return logs_handler