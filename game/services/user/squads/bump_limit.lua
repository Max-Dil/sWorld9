-- game/services/user/squads/bump_limit.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local check_user_id = require("services.user.squads.check_user_id")
local user_get_key = require("services.user.get_key")

local bump_limit = function (user_id)
    if not check_user_id("bump_limit:", user_id) then
        return nil, "common.user_id_invalid"
    end

    local res, err = sqlite:execute([[
        UPDATE users
        SET limit_squads = MAX(1, CAST(ROUND((count_cells + captured_territories) * 0.25) AS INTEGER))
        WHERE id = ?;
    ]], user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/squads/bump_limit.lua] bump_limit: ошибка пересчёта лимита отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

return bump_limit