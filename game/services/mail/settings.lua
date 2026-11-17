-- game/services/mail/settings.lua
local config = require("libs.config")

local retention_days = function ()
    local value = config.get_number("MAIL_RETENTION_DAYS")

    if not value or value < 1 or value % 1 ~= 0 then
        return 7
    end

    return value
end

local retention_seconds = function ()
    return retention_days() * 86400
end

local expires_at = function ()
    return os.time() + retention_seconds()
end

local exports = {}

exports.retention_days = retention_days
exports.retention_seconds = retention_seconds
exports.expires_at = expires_at

return exports