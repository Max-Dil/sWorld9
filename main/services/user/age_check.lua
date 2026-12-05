-- main/services/user/age_check.lua
local logs = require("luhtp.logs")
local legal = require("config.legal")

local age_check = function (age_confirmed, ip)
    local host = tostring(ip)

    if type(age_confirmed) ~= "boolean" then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Подтверждение возраста не передано или имеет неверный тип. тип: %s, ip: %s",
                type(age_confirmed), host))
        return nil, "user.age_confirm_required"
    end

    if not age_confirmed then
        logs:write("info",
            string.format("[main/services/user/age_check.lua] Подтверждение возраста: отказ. минимум: %d, время: %s, ip: %s",
                legal.age_min, os.date("!%Y-%m-%dT%H:%M:%SZ"), host))
        return nil, "user.age_too_young"
    end

    logs:write("info",
        string.format("[main/services/user/age_check.lua] Подтверждение возраста: пройдено. минимум: %d, время: %s, ip: %s",
            legal.age_min, os.date("!%Y-%m-%dT%H:%M:%SZ"), host))

    return true
end

return age_check