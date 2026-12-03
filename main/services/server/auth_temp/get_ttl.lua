-- main/services/server/auth_temp/get_ttl.lua
local config = require("libs.config")
local constants = require("services.server.auth_temp.constants")

local get_ttl = function ()
    local ttl = config.get_number("SERVER_AUTH_CODE_TTL")

    if not ttl or ttl < 1 then
        return constants.DEFAULT_TTL
    end

    return ttl
end

return get_ttl