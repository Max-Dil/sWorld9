-- game/rest/ws/handlers/messages/admin/scripts_list.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts = require("services.user.admin.scripts")

local scripts_list = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_list.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local kind = data.kind

    if kind ~= "lua" and kind ~= "sql" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_list.lua] Некорректный вид скриптов. kind: %s",
                tostring(kind)))
        result.error = "admin.kind_invalid"
        return
    end

    local items = admin_scripts.list(kind)

    result.data = {
        kind = kind,
        scripts = items
    } -- TODO: проверить если kind не нужен то убрать его и экономя gc убрать таблицу
end

return scripts_list