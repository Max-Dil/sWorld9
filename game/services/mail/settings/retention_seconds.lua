-- game/services/mail/settings/retention_seconds.lua
local retention_days = require("services.mail.settings.retention_days")

local retention_seconds = function ()
    return retention_days() * 86400
end

return retention_seconds