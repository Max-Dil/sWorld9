-- game/services/user/squads/check_user_id.lua
local logs = require("luhtp.logs")

local check_user_id = function (fn_name, user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/squads/check_user_id.lua] %s user_id не является целым числом. user_id: %s, тип: %s",
                fn_name, tostring(user_id), type(user_id)))
        return false
    end

    return true
end

return check_user_id