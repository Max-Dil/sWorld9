-- game/services/studio/audio/ensure_dir.lua
local logs = require("luhtp.logs")
local quote = require("services.studio.audio.quote")

local ensure_dir = function (path)
    local status = os.execute("mkdir -p " .. quote(path))

    if status == true or status == 0 then
        return true
    end

    logs:write("error", string.format(
        "[services/studio/audio/ensure_dir.lua] Не удалось создать каталог звуков. путь: %s, статус: %s",
            tostring(path), tostring(status)))
    return nil, "studio.audio_dir_failed"
end

return ensure_dir