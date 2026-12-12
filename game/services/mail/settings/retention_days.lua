-- game/services/mail/settings/retention_days.lua
local config = require("libs.config")

local retention_days = function ()
    local value = config.get_number("MAIL_RETENTION_DAYS")

    if not value or value < 1 or value % 1 ~= 0 then
        return 36500
    end

    return value
end

return retention_days