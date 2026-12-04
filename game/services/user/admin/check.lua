-- game/services/user/admin/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (ws)
    if type(ws) ~= "table" or type(ws.user_id) ~= "number" or ws.is_admin ~= true then
        logs:write("warning",
            string.format("[services/user/admin/check.lua] Попытка обращения к админ API без прав администратора."))
        return nil, "admin.access_denied"
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/check.lua] Не валидный id администратора. admin_id: %s",
                tostring(admin_id)))
        return nil, "admin.access_denied"
    end

    local stmt, err = sqlite:prepare("SELECT is_admin FROM users WHERE id = ?")
    if not stmt then
        logs:write("error", string.format(
            "[services/user/admin/check.lua] Не удалось подготовить запрос. admin_id: %d, ошибка: %s",
                admin_id, err or sqlite:errmsg()))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(admin_id)
    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/user/admin/check.lua] Администратор не найден в бд. admin_id: %d, код: %s",
                admin_id, tostring(res)))
        return nil, "admin.access_denied"
    end

    if stmt:get_value(0) ~= 1 then
        logs:write("warning", string.format(
            "[services/user/admin/check.lua] Права администратора отозваны. admin_id: %d",
                admin_id))
        return nil, "admin.access_denied"
    end

    return true
end

return check