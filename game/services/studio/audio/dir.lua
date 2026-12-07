-- game/services/studio/audio/dir.lua
local config = require("libs.config")
local logs = require("luhtp.logs")

local dir = function (id)
    local base = config.get("SOUND_OUTPUT_DIR") or "data/studio_audio"

    if type(base) ~= "string" or base == "" then
        logs:write("error", string.format(
            "[services/studio/audio/dir.lua] Некорректный каталог звуков. SOUND_OUTPUT_DIR: %s",
                tostring(base)))
        return nil, "studio.audio_dir_invalid"
    end

    return string.format("%s/%d", base, id)
end

return dir