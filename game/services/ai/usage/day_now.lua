-- game/services/ai/usage/day_now.lua
local logs = require("luhtp.logs")

local day_now = function ()
    local day = tonumber(os.date("%Y%m%d"))
    if not day then
        logs:write("error", "[services/ai/usage/day_now.lua] Не удалось получить текущую дату.")
        return nil, "ai.usage_failed"
    end

    return day
end

return day_now