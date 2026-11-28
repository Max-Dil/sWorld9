-- game/services/clans/member_clan.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local member_clan = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/member_clan.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "clans.check_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT clan_id
        FROM clan_members
        WHERE user_id = ? AND role != 'ex'
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/member_clan.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.check_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil
    else
        logs:write("error", string.format(
            "[services/clans/member_clan.lua] Ошибка чтения членства. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "clans.check_failed"
    end
end

return member_clan