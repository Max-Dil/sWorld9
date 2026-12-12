-- game/services/telegram/enabled.lua
local config = require("libs.config")

local enabled = function ()
    local value = config.get_bool("TELEGRAM_ENABLED")

    if value == nil then
        return true
    end

    return value
end

return enabled