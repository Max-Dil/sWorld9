-- game/services/ai/llm/get_timeout.lua
local config = require("libs.config")
local constants = require("services.ai.llm.constants")

local get_timeout = function ()
    local value = config.get_number("AI_REQUEST_TIMEOUT")

    if type(value) ~= "number" or value < constants.min_timeout or value > constants.max_timeout then
        return constants.default_timeout
    end

    return value
end

return get_timeout