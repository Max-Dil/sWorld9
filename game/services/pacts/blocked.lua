-- game/services/pacts/blocked.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local blocked = function (user_a, user_b)
    if type(user_a) ~= "number" or user_a % 1 ~= 0 or user_a == 0
        or type(user_b) ~= "number" or user_b % 1 ~= 0 or user_b == 0 then
        logs:write("warning", string.format(
            "[services/pacts/blocked.lua] Некорректные id игроков. user_a: %s, user_b: %s",
                tostring(user_a), tostring(user_b)))
        return nil, "pacts.check_failed"
    end

    if user_a == user_b then
        return false
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1
        FROM pact_requests
        WHERE ((sender_id = ? AND target_id = ?) OR (sender_id = ? AND target_id = ?))
            AND status = 'accepted'
            AND pact_expires_at > ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/pacts/blocked.lua] Не удалось подготовить запрос пакта. user_a: %d, user_b: %d, ошибка: %s",
                user_a, user_b, tostring(err or sqlite:errmsg())))
        return nil, "pacts.check_failed"
    end

    stmt:bind_values(user_a, user_b, user_b, user_a, os.time())
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[services/pacts/blocked.lua] Ошибка проверки пакта. user_a: %d, user_b: %d, код: %s, ошибка: %s",
                user_a, user_b, tostring(res), tostring(sqlite:errmsg())))
        return nil, "pacts.check_failed"
    end
end

return blocked