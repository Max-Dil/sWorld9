-- game/services/clans/invite_join.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local join = require("services.clans.join")

local join_invite = function (user_id, token)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/invite_join.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(token) ~= "string" or #token == 0 or #token > 64 then
        logs:write("warning", string.format(
            "[services/clans/invite_join.lua] Некорректный токен приглашения. user_id: %d",
                user_id))
        return nil, "clans.invite_invalid"
    end

    local now = os.time()

    local cleanup_res, cleanup_err = sqlite:execute([[
        DELETE FROM clan_invites
        WHERE expires_at <= ?
    ]], now)

    if cleanup_res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Не удалось удалить устаревшие ссылки. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(cleanup_res), tostring(cleanup_err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT clan_id, expires_at
        FROM clan_invites
        WHERE token = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Не удалось подготовить запрос ссылки. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    stmt:bind_values(token)

    if stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/clans/invite_join.lua] Ссылка не найдена или устарела. user_id: %d",
                user_id))
        return nil, "clans.invite_invalid"
    end

    local clan_id = stmt:get_value(0)
    local expires_at = stmt:get_value(1)

    if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1
        or type(expires_at) ~= "number" or expires_at <= now then
        logs:write("warning", string.format(
            "[services/clans/invite_join.lua] Некорректная запись ссылки. user_id: %d, clan_id: %s, expires_at: %s",
                user_id, tostring(clan_id), tostring(expires_at)))
        return nil, "clans.invite_invalid"
    end

    local name_stmt, name_err = sqlite:prepare([[
        SELECT name
        FROM clans
        WHERE id = ?
        LIMIT 1
    ]])

    if not name_stmt then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                user_id, tostring(name_err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    name_stmt:bind_values(clan_id)

    if name_stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/clans/invite_join.lua] Клан ссылки не найден. user_id: %d, clan_id: %d",
                user_id, clan_id))
        return nil, "clans.invite_invalid"
    end

    local clan_name = name_stmt:get_value(0)

    if type(clan_name) ~= "string" then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Некорректное имя клана ссылки. user_id: %d, clan_id: %d",
                user_id, clan_id))
        return nil, "clans.invite_failed"
    end

    local joined, join_err = join(user_id, clan_id, true)

    if not joined then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Вход по ссылке не выполнен. user_id: %d, clan_id: %d, код: %s",
                user_id, clan_id, tostring(join_err)))
        return nil, join_err or "clans.join_failed"
    end

    local delete_res, delete_err = sqlite:execute([[
        DELETE FROM clan_invites
        WHERE token = ?
    ]], token)

    if delete_res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/clans/invite_join.lua] Не удалось удалить использованную ссылку. user_id: %d, token: %s, код: %s, ошибка: %s",
                user_id, token, tostring(delete_res), tostring(delete_err or sqlite:errmsg())))
        return nil, "clans.invite_failed"
    end

    logs:write("info", string.format(
        "[services/clans/invite_join.lua] Игрок вступил в клан по ссылке. user_id: %d, clan_id: %d",
            user_id, clan_id))

    return clan_name
end

return join_invite