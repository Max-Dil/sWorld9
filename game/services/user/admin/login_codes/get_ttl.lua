-- game/services/user/admin/login_codes/get_ttl.lua
local config = require("libs.config")

local get_ttl = function ()
    local ttl = config.get_number("ADMIN_LOGIN_CODE_TTL")

    if not ttl or ttl < 1 then
        return 60
    end

    return ttl
end

return get_ttl