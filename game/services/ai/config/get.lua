-- game/services/ai/config/get.lua
local ai_config_all = require("services.ai.config.all")
local logs = require("luhtp.logs")

local get = function (name)
    if type(name) ~= "string" or name == "" then
        logs:write("warning",
            string.format("[services/ai/config/get.lua] Имя провайдера должно быть непустой строкой. Name: %s, Тип: %s",
                tostring(name), type(name)))
        return nil, "ai.provider_name_invalid"
    end

    local providers = ai_config_all()
    local provider = providers[name]

    if not provider then
        logs:write("warning",
            string.format("[services/ai/config/get.lua] Провайдер ИИ не найден. Name: %s",
                name))
        return nil, "ai.provider_not_found"
    end

    return provider
end

return get