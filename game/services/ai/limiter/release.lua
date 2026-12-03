-- game/services/ai/limiter/release.lua
local logs = require("luhtp.logs")
local states_ai_limiter = require("states.ai.limiter")

local release = function ()
    if states_ai_limiter.active <= 0 then
        logs:write("warning", "[services/ai/limiter/release.lua] Попытка освободить слот при нулевом счетчике активных запросов.")
        return false
    end

    states_ai_limiter.active = states_ai_limiter.active - 1
    return true
end

return release