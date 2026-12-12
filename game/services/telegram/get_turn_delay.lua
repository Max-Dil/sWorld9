-- game/services/telegram/get_turn_delay.lua
local config = require("libs.config")
local constants = require("services.telegram.constants")

local get_turn_delay = function ()
    local delay_ms = config.get_number("TELEGRAM_TURN_DELAY_MS")

    if not delay_ms or delay_ms < 0 then
        return constants.DEFAULT_TURN_DELAY_MS
    end

    return delay_ms
end

return get_turn_delay