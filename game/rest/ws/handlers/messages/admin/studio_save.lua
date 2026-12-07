-- game/rest/ws/handlers/messages/admin/studio_save.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local studio_save = require("services.studio.save")
local studio_compile = require("services.studio.compile")
local constants = require("services.studio.constants")

local studio_save_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local name = data.name

    if type(name) ~= "string" or name == "" or #name > constants.max_name_length then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Некорректное название сценария. admin_id: %d, тип: %s",
                admin_id, type(name)))
        result.error = "studio.name_invalid"
        return
    end

    local description = data.description

    if description ~= nil and type(description) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Некорректное описание сценария. admin_id: %d, тип: %s",
                admin_id, type(description)))
        result.error = "studio.description_invalid"
        return
    end

    if description == nil then
        description = ""
    end

    if #description > constants.max_description_length then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Слишком длинное описание сценария. admin_id: %d, длина: %d",
                admin_id, #description))
        result.error = "studio.description_invalid"
        return
    end

    local code = data.code

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Некорректный код сценария. admin_id: %d, тип: %s",
                admin_id, type(code)))
        result.error = "studio.code_invalid"
        return
    end

    if #code > constants.max_code_bytes then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Код сценария превышает лимит. admin_id: %d, размер: %d",
                admin_id, #code))
        result.error = "studio.limit_exceeded"
        return
    end

    local id = data.id

    if id ~= nil and not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local music = data.music

    if music ~= nil and type(music) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Некорректная партитура музыки. admin_id: %d, тип: %s",
                admin_id, type(music)))
        result.error = "studio.music_invalid"
        return
    end

    local saved, save_err = studio_save(id, name, description, code, admin_id, music)

    if not saved then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Не удалось сохранить сценарий. admin_id: %d, id: %s, ошибка: %s",
                admin_id, tostring(id), tostring(save_err)))
        result.error = save_err or "studio.save_failed"
        return
    end

    local compiled, compile_err = studio_compile(saved.id)

    if not compiled then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/studio_save.lua] Не удалось скомпилировать сценарий. admin_id: %d, id: %d, ошибка: %s",
                admin_id, saved.id, tostring(compile_err)))
        result.error = compile_err or "studio.compile_failed"
        return
    end

    local page = {}

    for i = 1, math.min(#compiled.steps, constants.default_steps_limit) do
        page[#page + 1] = compiled.steps[i]
    end

    result.data = {
        id = saved.id,
        created = saved.created,
        total = compiled.total,
        duration = compiled.duration,
        duration_ms = compiled.duration_ms,
        compiled = compiled.compiled,
        background = compiled.background,
        camera = compiled.camera,
        audio = compiled.audio,
        errors = compiled.errors,
        warnings = compiled.warnings,
        offset = 0,
        limit = constants.default_steps_limit,
        steps = page
    }

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/studio_save.lua] Администратор user_id: %d сохранил сценарий. id: %d, создан: %s, шагов: %d, ошибок: %d",
            admin_id, saved.id, tostring(saved.created), compiled.total, #compiled.errors))
end

return studio_save_handler