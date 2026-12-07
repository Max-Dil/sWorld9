-- game/services/studio/audio/name.lua
local constants = require("services.studio.constants")

local name = function (value)
    if type(value) ~= "string" or value == "" or #value > constants.max_audio_name_length then
        return false
    end

    if string.match(value, "^[a-z0-9_]+$") == nil then
        return false
    end

    return true
end

return name