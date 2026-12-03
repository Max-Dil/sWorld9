-- game/services/ai/limiter/get_max_concurrent.lua
local config = require("libs.config")
local constants = require("services.ai.limiter.constants")

local get_max_concurrent = function ()
    local value = config.get_number("AI_MAX_CONCURRENT")

    if type(value) ~= "number" or value < constants.min_limit or value > constants.max_limit then
        return constants.default_limit
    end

    return math.floor(value)
end

return get_max_concurrent