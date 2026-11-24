-- game/services/user/squads.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local user_get_key = require("services.user.get_key")

local check_user_id = function (fn_name, user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/squads.lua] %s user_id не является целым числом. user_id: %s, тип: %s",
                fn_name, tostring(user_id), type(user_id)))
        return false
    end

    return true
end

local check_add = function (user_id)
    if not check_user_id("check_add:", user_id) then
        return nil, "common.user_id_invalid"
    end

    local row, err = user_get_key(user_id, "count_squads, limit_squads", true)

    if not row then
        logs:write("error", string.format(
            "[services/user/squads.lua] check_add: данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.player_not_found"
    end

    local count_squads = row[1]
    local limit_squads = row[2]

    if type(count_squads) ~= "number" or type(limit_squads) ~= "number" then
        logs:write("error", string.format(
            "[services/user/squads.lua] check_add: некорректные счётчики отрядов. user_id: %d, count_squads: %s, limit_squads: %s",
                user_id, tostring(count_squads), tostring(limit_squads)))
        return nil, "common.player_not_found"
    end

    if count_squads >= limit_squads then
        logs:write("warning", string.format(
            "[services/user/squads.lua] check_add: достигнут лимит отрядов. user_id: %d, count_squads: %d, limit_squads: %d",
                user_id, count_squads, limit_squads))
        return nil, "unit.squads_limit"
    end

    local res, exec_err = sqlite:execute("UPDATE users SET count_squads = count_squads + 1 WHERE id = ?;", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/squads.lua] check_add: ошибка увеличения счётчика отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(exec_err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

local sub = function (user_id)
    if not check_user_id("sub:", user_id) then
        return nil, "common.user_id_invalid"
    end

    local res, err = sqlite:execute("UPDATE users SET count_squads = MAX(count_squads - 1, 0) WHERE id = ?;", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/squads.lua] sub: ошибка уменьшения счётчика отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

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
            "[services/user/squads.lua] bump_limit: ошибка пересчёта лимита отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "user.update_failed"
    end

    return true
end

local exports = {}

exports.check_add = check_add
exports.sub = sub
exports.bump_limit = bump_limit

return exports