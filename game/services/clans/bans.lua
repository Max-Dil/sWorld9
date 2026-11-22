-- game/services/clans/bans.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local bans = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/bans.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local actor_stmt, actor_err = sqlite:prepare([[
        SELECT clan_id, role
        FROM clan_members
        WHERE user_id = ? AND role != 'ex'
        LIMIT 1
    ]])

    if not actor_stmt then
        logs:write("error", string.format(
            "[services/clans/bans.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                user_id, tostring(actor_err or sqlite:errmsg())))
        return nil, "clans.bans_failed"
    end

    actor_stmt:bind_values(user_id)

    if actor_stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/clans/bans.lua] Игрок не состоит в клане. user_id: %d",
                user_id))
        return nil, "clans.not_in_clan"
    end

    local clan_id = actor_stmt:get_value(0)
    local role = actor_stmt:get_value(1)

    if role ~= "leader" then
        logs:write("warning", string.format(
            "[services/clans/bans.lua] Бан-лист доступен только главе. user_id: %d, роль: %s",
                user_id, tostring(role)))
        return nil, "clans.no_permission"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            cb.user_id,
            cb.banned_at,
            u.username,
            k.username AS kicker_name
        FROM clan_bans cb
        JOIN users u ON u.id = cb.user_id
        LEFT JOIN users k ON k.id = cb.kicker_id
        WHERE cb.clan_id = ?
        ORDER BY cb.banned_at DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/bans.lua] Не удалось подготовить запрос бан-листа. clan_id: %d, ошибка: %s",
                clan_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.bans_failed"
    end

    stmt:bind_values(clan_id, 200)

    local rows = {}

    for row in stmt:nrows() do
        if type(row.user_id) == "number" and row.user_id % 1 == 0 then
            rows[#rows + 1] = {
                user_id = row.user_id,
                username = type(row.username) == "string" and row.username or nil,
                kicker_name = type(row.kicker_name) == "string" and row.kicker_name or nil,
                banned_at = type(row.banned_at) == "number" and row.banned_at or 0
            }
        else
            logs:write("warning", string.format(
                "[services/clans/bans.lua] Некорректная строка бан-листа. clan_id: %d, user_id: %s",
                    clan_id, tostring(row.user_id)))
        end
    end

    return {
        clan_id = clan_id,
        bans = rows,
        total = #rows
    }
end

return bans