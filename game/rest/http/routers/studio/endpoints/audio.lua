-- game/rest/http/routers/studio/endpoints/audio.lua
local session_get_profile = require("services.main.session.get_profile")
local audio_resolve = require("services.studio.audio.resolve")
local logs = require("luhtp.logs")

local audio = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local header = req.headers.authorization

    if type(header) ~= "string" or header:sub(1, 7) ~= "Bearer " then
        logs:write("warning",
            string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Нет токена сессии. Host: %s",
                host))
        return res:status(401):json({ code = "common.not_authorized" })
    end

    local token = header:sub(8)

    if token == "" or #token > 43 then
        logs:write("warning",
            string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Не валидный токен сессии. Host: %s",
                host))
        return res:status(401):json({ code = "common.not_authorized" })
    end

    local user, err = session_get_profile(token)

    if not user then
        logs:write("warning",
            string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Сессия не найдена. error: %s, Host: %s",
                tostring(err), host))
        return res:status(401):json({ code = err or "common.not_authorized" })
    end

    if user.is_admin ~= true then
        logs:write("warning",
            string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Доступ запрещён. user_id: %d, Host: %s",
                user.id, host))
        return res:status(404):json({ code = "common.not_found" })
    end

    local id = tonumber(req.params.id)
    local file = req.params.file
    local path, resolve_err = audio_resolve(id, file)

    if not path then
        logs:write("warning",
            string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Файл звука не отдан. id: %s, файл: %s, ошибка: %s, Host: %s",
                tostring(req.params.id), tostring(file), tostring(resolve_err), host))
        return res:status(404):json({ code = resolve_err or "studio.audio_file_not_found" })
    end

    local content_type = "audio/wav"

    if string.sub(file, -4) == ".mp3" then
        content_type = "audio/mpeg"
    end

    res:set_header("Cache-Control", "no-store")

    logs:write("info",
        string.format("[game/rest/http/routers/studio/endpoints/audio.lua] Файл звука отдан. id: %d, файл: %s, Host: %s",
            id, file, host))

    return res:status(200):send_file(path, content_type)
end

return audio