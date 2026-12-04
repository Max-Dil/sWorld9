-- game/services/mail/settings/expires_at.lua
local retention_seconds = require("services.mail.settings.retention_seconds")

local expires_at = function ()
    return os.time() + retention_seconds()
end

return expires_at