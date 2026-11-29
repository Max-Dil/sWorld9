-- game/services/clans/invite_list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local list = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/invite_list.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local member_stmt, member_err = sqlite:prepare([[
        SELECT clan_id, role
        FROM clan_members
        WHERE user_id = ? AND role != 'ex'
        LIMIT 1
    ]])

    if not member_stmt then
        logs:write("error", string.format(
            "[services/clans/invite_list.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                user_id, tostring(member_err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    member_stmt:bind_values(user_id)

    if member_stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/clans/invite_list.lua] Игрок не состоит в клане. user_id: %d",
                user_id))
        return nil, "clans.not_in_clan"
    end

    local clan_id = member_stmt:get_value(0)
    local actor_role = member_stmt:get_value(1)

    if actor_role ~= "leader" and actor_role ~= "deputy" then
        logs:write("warning", string.format(
            "[services/clans/invite_list.lua] Список ссылок доступен главе или заместителю. user_id: %d, роль: %s",
                user_id, tostring(actor_role)))
        return nil, "clans.no_permission"
    end

    local now = os.time()

    local cleanup_res, cleanup_err = sqlite:execute([[
        DELETE FROM clan_invites
        WHERE expires_at <= ?
    ]], now)

    if cleanup_res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/clans/invite_list.lua] Не удалось удалить устаревшие ссылки. clan_id: %d, код: %s, ошибка: %s",
                clan_id, tostring(cleanup_res), tostring(cleanup_err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT token, created_at, expires_at
        FROM clan_invites
        WHERE clan_id = ?
        ORDER BY id DESC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/invite_list.lua] Не удалось подготовить запрос списка. clan_id: %d, ошибка: %s",
                clan_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    stmt:bind_values(clan_id)

    local invites = {}

    for row in stmt:nrows() do
        if type(row.token) == "string"
            and type(row.created_at) == "number"
            and type(row.expires_at) == "number" then
            invites[#invites + 1] = {
                token = row.token,
                created_at = row.created_at,
                expires_at = row.expires_at
            }
        else
            logs:write("warning", string.format(
                "[services/clans/invite_list.lua] Некорректная строка ссылки. clan_id: %d, token: %s",
                    clan_id, tostring(row.token)))
        end
    end

    return invites
end

return list