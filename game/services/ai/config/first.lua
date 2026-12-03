-- game/services/ai/config/first.lua
local ai_config_all = require("services.ai.config.all")
local logs = require("luhtp.logs")

local first = function ()
    local providers = ai_config_all()

    if not providers[1] then
        logs:write("warning", "[services/ai/config/first.lua] Список провайдеров ИИ пуст")
        return nil, "ai.providers_empty"
    end

    return providers[1].name
end

return first