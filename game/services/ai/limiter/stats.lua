-- game/services/ai/limiter/stats.lua
local states_ai_limiter = require("states.ai.limiter")
local ai_limiter_get_max_concurrent = require("services.ai.limiter.get_max_concurrent")

local stats = function ()
    return {
        active = states_ai_limiter.active,
        queued = #states_ai_limiter.waiters,
        limit = ai_limiter_get_max_concurrent()
    }
end

return stats