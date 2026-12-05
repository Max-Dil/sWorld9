-- game/services/premium/active.lua
local logs = require("luhtp.logs")

local active = function (is_premium, premium_until)
    if type(is_premium) ~= "boolean" then
        logs:write("warning",
            string.format("[services/premium/active.lua] Флаг премиума не является булевым. Is_Premium: %s, Тип: %s",
                tostring(is_premium), type(is_premium)))
        return nil, "premium.flag_invalid"
    end

    if premium_until ~= nil and (type(premium_until) ~= "number" or premium_until % 1 ~= 0) then
        logs:write("warning",
            string.format("[services/premium/active.lua] Срок премиума не является целым числом. Premium_Until: %s, Тип: %s",
                tostring(premium_until), type(premium_until)))
        return nil, "premium.until_invalid"
    end

    if not is_premium then
        return false
    end

    if premium_until == nil then
        return true
    end

    return premium_until > os.time()
end

return active
