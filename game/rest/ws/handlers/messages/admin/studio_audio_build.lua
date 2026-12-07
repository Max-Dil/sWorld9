-- game/rest/ws/handlers/messages/admin/studio_audio_build.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local studio_is_id = require("services.studio.is_id")
local audio_build = require("services.studio.audio.build")

local studio_audio_build_handler = function (result, data, ws)
    local ok, err = admin_check(ws)
    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_audio_build.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id
    local id = data.id

    if not studio_is_id(id) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/studio_audio_build.lua] Некорректный id сценария. admin_id: %d, id: %s",
                admin_id, tostring(id)))
        result.error = "studio.id_invalid"
        return
    end

    local manifest, build_err = audio_build(id)

    if not manifest then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/studio_audio_build.lua] Не удалось собрать звуки. admin_id: %d, id: %d, ошибка: %s",
                admin_id, id, tostring(build_err)))
        result.error = build_err or "studio.audio_build_failed"
        return
    end

    result.data = {
        id = id,
        built_at = manifest.built_at,
        duration_ms = manifest.duration_ms,
        sfx = manifest.sfx,
        music = manifest.music,
        layers = manifest.layers,
        file = manifest.file,
        format = manifest.format,
        bytes = manifest.bytes
    }

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/studio_audio_build.lua] Администратор user_id: %d собрал звук сценарии. id: %d, слоёв: %d, эффектов: %d, треков: %d",
            admin_id, id, manifest.layers, manifest.sfx, manifest.music))
end

return studio_audio_build_handler