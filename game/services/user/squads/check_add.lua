-- game/services/user/squads/check_add.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local check_user_id = require("services.user.squads.check_user_id")
local user_get_key = require("services.user.get_key")

local check_add = function (user_id)
    if not check_user_id("check_add:", user_id) then
        return nil, "common.user_id_invalid"
    end

    local row, err = user_get_key(user_id, "count_squads, limit_squads", true)

    if not row then
        logs:write("error", string.format(
            "[services/user/squads/check_add.lua] check_add: данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local count_squads = row[1]
    local limit_squads = row[2]

    if type(count_squads) ~= "number" or type(limit_squads) ~= "number" then
        logs:write("error", string.format(
            "[services/user/squads/check_add.lua] check_add: некорректные счётчики отрядов. user_id: %d, count_squads: %s, limit_squads: %s",
                user_id, tostring(count_squads), tostring(limit_squads)))
        return nil, "common.player_not_found"
    end

    if count_squads >= limit_squads then
        logs:write("warning", string.format(
            "[services/user/squads/check_add.lua] check_add: достигнут лимит отрядов. user_id: %d, count_squads: %d, limit_squads: %d",
                user_id, count_squads, limit_squads))
        return nil, "unit.squads_limit"
    end

    local res, exec_err = sqlite:execute("UPDATE users SET count_squads = count_squads + 1 WHERE id = ?;", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/squads/check_add.lua] check_add: ошибка увеличения счётчика отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(exec_err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

return check_add