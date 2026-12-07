-- game/rest/ws/handlers/messages/admin/studio_compile.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local studio_compile = require("services.studio.compile")
local constants = require("services.studio.constants")

local studio_compile_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_compile.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local id = data.id

    if not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_compile.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local compiled, compile_err = studio_compile(id)

    if not compiled then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/studio_compile.lua] Не удалось скомпилировать сценарий. admin_id: %d, id: %d, ошибка: %s",
                admin_id, id, tostring(compile_err)))
        result.error = compile_err or "studio.compile_failed"
        return
    end

    local page = {}

    for i = 1, math.min(#compiled.steps, constants.default_steps_limit) do
        page[#page + 1] = compiled.steps[i]
    end

    result.data = {
        id = id,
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

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/admin/studio_compile.lua] Сценарий скомпилирован. admin_id: %d, id: %d, шагов: %d, ошибок: %d",
            admin_id, id, compiled.total, #compiled.errors))
end

return studio_compile_handler