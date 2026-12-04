-- game/services/user/squads/sub.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local check_user_id = require("services.user.squads.check_user_id")
local user_get_key = require("services.user.get_key")

local sub = function (user_id)
    if not check_user_id("sub:", user_id) then
        return nil, "common.user_id_invalid"
    end

    local res, err = sqlite:execute("UPDATE users SET count_squads = MAX(count_squads - 1, 0) WHERE id = ?;", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/squads/sub.lua] sub: ошибка уменьшения счётчика отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

return sub