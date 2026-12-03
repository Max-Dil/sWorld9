-- main/services/captcha/trusted_ip/is_enabled.lua
local config = require("libs.config")

local is_enabled = function ()
    local base = config.get("CAPTCHA_URL")

    return type(base) == "string" and base ~= ""
end

return is_enabled