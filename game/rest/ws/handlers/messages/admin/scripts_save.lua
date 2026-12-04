-- game/rest/ws/handlers/messages/admin/scripts_save.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local admin_scripts_is_id = require("services.user.admin.scripts.is_id")
local admin_scripts_extract_params = require("services.user.admin.scripts.extract_params")
local admin_scripts_save = require("services.user.admin.scripts.save")
local uuid = require("libs.uuid")

local scripts_save = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local kind = data.kind

    if kind ~= "lua" and kind ~= "sql" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректный вид скрипта. admin_id: %d, kind: %s",
                admin_id, tostring(kind)))
        result.error = "admin.kind_invalid"
        return
    end

    local name = data.name

    if type(name) ~= "string" or name == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректное название скрипта. admin_id: %d, тип: %s",
                admin_id, type(name)))
        result.error = "admin.name_invalid"
        return
    end

    local description = data.description

    if description ~= nil and type(description) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректное описание скрипта. admin_id: %d, тип: %s",
                admin_id, type(description)))
        result.error = "admin.description_invalid"
        return
    end

    if description == "" then
        description = nil
    end

    local code = data.code

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректный код скрипта. admin_id: %d, тип: %s",
                admin_id, type(code)))
        result.error = "admin.code_invalid"
        return
    end

    local id = data.id

    if id ~= nil and not admin_scripts_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректный id скрипта. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "admin.id_invalid"
        return
    end

    if not id then
        id = uuid()
    end

    local script_type = "script"

    if kind == "lua" then
        script_type = data.script_type
        if script_type ~= "script" and script_type ~= "block" then
            logs:write("warning", string.format(
                "[rest/ws/handlers/messages/admin/scripts_save.lua] Некорректный тип скрипта. admin_id: %d, тип: %s",
                    admin_id, tostring(script_type)))
            result.error = "admin.type_invalid"
            return
        end
    end

    local record = {
        id = id,
        kind = kind,
        type = script_type,
        name = name,
        description = description,
        code = code
    }

    if kind == "lua" and script_type == "block" then
        local params = admin_scripts_extract_params(code)
        if #params > 0 then
            record.params = params
        end
    end

    local saved, save_err = admin_scripts_save(record)
    if not saved then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/scripts_save.lua] Не удалось сохранить скрипт. admin_id: %d, id: %s, ошибка: %s",
                admin_id, id, tostring(save_err)))
        result.error = save_err or "admin.save_failed"
        return
    end

    result.data = {
        id = saved.id,
        updated = saved.updated,
        params = saved.params
    }

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/scripts_save.lua] Администратор user_id: %d сохранил %s скрипт. id: %s, название: '%s'",
            admin_id, kind, saved.id, name))
end

return scripts_save