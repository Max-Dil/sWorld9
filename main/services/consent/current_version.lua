-- main/services/consent/current_version.lua
local legal = require("config.legal")

local current_version = function ()
    return legal.policy_version
end

return current_version