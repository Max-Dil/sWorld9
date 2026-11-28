-- game/services/clans/blocked.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local blocked = function (user_a, user_b)
    if type(user_a) ~= "number" or user_a % 1 ~= 0 or user_a == 0
        or type(user_b) ~= "number" or user_b % 1 ~= 0 or user_b == 0 then
        logs:write("warning", string.format(
            "[services/clans/blocked.lua] Некорректные id игроков. user_a: %s, user_b: %s",
                tostring(user_a), tostring(user_b)))
        return nil, "clans.check_failed"
    end

    if user_a == user_b then
        return false
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1
        FROM clan_members a
        JOIN clan_members b ON b.clan_id = a.clan_id AND b.user_id = ? AND b.role != 'ex'
        WHERE a.user_id = ? AND a.role != 'ex'
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/blocked.lua] Не удалось подготовить запрос клана. user_a: %d, user_b: %d, ошибка: %s",
                user_a, user_b, tostring(err or sqlite:errmsg())))
        return nil, "clans.check_failed"
    end

    stmt:bind_values(user_b, user_a)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[services/clans/blocked.lua] Ошибка проверки клана. user_a: %d, user_b: %d, код: %s, ошибка: %s",
                user_a, user_b, tostring(res), tostring(sqlite:errmsg())))
        return nil, "clans.check_failed"
    end
end

return blocked