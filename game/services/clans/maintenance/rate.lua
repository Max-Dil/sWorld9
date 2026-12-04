-- game/services/clans/maintenance/rate.lua
local logs = require("luhtp.logs")
local config = require("libs.config")

local rate = function ()
    local value = config.get_number("CLAN_MAINTENANCE_RATE_PERCENT")

    if type(value) ~= "number" or value % 1 ~= 0 or value < 1 or value > 100 then
        logs:write("warning", string.format(
            "[services/clans/maintenance/rate.lua] Некорректный процент содержания, используется значение по умолчанию. значение: %s",
                tostring(config.get("CLAN_MAINTENANCE_RATE_PERCENT"))))
        return 10
    end

    return value
end

return rate