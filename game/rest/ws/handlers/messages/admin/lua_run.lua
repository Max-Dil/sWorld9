-- game/rest/ws/handlers/messages/admin/lua_run.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local exec_lua = require("services.user.admin.exec_lua")

local lua_run = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local code = data.code

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Некорректный код скрипта. admin_id: %d, тип: %s",
                admin_id, type(code)))
        result.error = "admin.code_invalid"
        return
    end

    local params = data.params

    if params ~= nil and type(params) ~= "table" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Параметры не являются таблицей. admin_id: %d, тип: %s",
                admin_id, type(params)))
        result.error = "admin.params_invalid"
        return
    end

    local res, exec_err = exec_lua(code, params)
    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Не удалось выполнить скрипт. admin_id: %d, ошибка: %s",
                admin_id, tostring(exec_err)))
        result.error = exec_err or "admin.exec_failed"
        return
    end

    result.data = res

    local log_code = #code > 2000 and code:sub(1, 2000) .. "...(обрезано)" or code

    if res.ok then
        logs:write("admin", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Администратор user_id: %d выполнил lua скрипт. длина: %d, время: %d мс, строк вывода: %d, скрипт:\n%s",
                admin_id, #code, res.duration, #res.output, log_code))
    else
        logs:write("admin", string.format(
            "[rest/ws/handlers/messages/admin/lua_run.lua] Ошибка выполнения lua скрипта. Администратор user_id: %d, время: %d мс, ошибка: %s, скрипт:\n%s",
                admin_id, res.duration, tostring(res.error), log_code))
    end
end

return lua_run