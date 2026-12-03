-- game/services/ai/usage/is_valid_ip.lua
local is_valid_ip = function (ip)
    return type(ip) == "string" and ip ~= ""
end

return is_valid_ip