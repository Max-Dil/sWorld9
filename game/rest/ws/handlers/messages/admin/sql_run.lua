-- game/rest/ws/handlers/messages/admin/sql_run.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local exec_sql = require("services.user.admin.exec_sql")

local sql_run = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/sql_run.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local code = data.code

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/sql_run.lua] Некорректный код запроса. admin_id: %d, тип: %s",
                admin_id, type(code)))
        result.error = "admin.code_invalid"
        return
    end

    local res, exec_err = exec_sql(code)
    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/sql_run.lua] Не удалось выполнить запрос. admin_id: %d, ошибка: %s",
                admin_id, tostring(exec_err)))
        result.error = exec_err or "admin.exec_failed"
        return
    end

    result.data = res

    local log_sql = #code > 2000 and code:sub(1, 2000) .. "...(обрезано)" or code

    if res.ok then
        logs:write("admin", string.format(
            "[rest/ws/handlers/messages/admin/sql_run.lua] Администратор user_id: %d выполнил sql запрос. длина: %d, время: %d мс, строк: %d, изменений: %d, запрос:\n%s",
                admin_id, #code, res.duration, res.n_rows, res.changes, log_sql))
    else
        logs:write("admin", string.format(
            "[rest/ws/handlers/messages/admin/sql_run.lua] Ошибка выполнения sql запроса. Администратор user_id: %d, время: %d мс, ошибка: %s, запрос:\n%s",
                admin_id, res.duration, tostring(res.error), log_sql))
    end
end

return sql_run