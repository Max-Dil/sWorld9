-- game/services/clans/invite_create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local uuid = require("libs.uuid")

local TTL = 86400
local MAX_ACTIVE = 10

local create = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/invite_create.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local clan_id
    local token
    local expires_at
    local tx_error

    local tx_callback = function ()
        local actor_stmt, actor_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not actor_stmt then
            tx_error = "clans.invite_failed"
            logs:write("error", string.format(
                "[services/clans/invite_create.lua] Не удалось подготовить запрос актора. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/invite_create.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local actor_role = actor_stmt:get_value(1)

        if actor_role ~= "leader" and actor_role ~= "deputy" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/invite_create.lua] Ссылку создают глава или заместитель. user_id: %d, роль: %s",
                    user_id, tostring(actor_role)))
            error(tx_error)
        end

        local now = os.time()

        local cleanup_res, cleanup_err = sqlite:execute([[
            DELETE FROM clan_invites
            WHERE expires_at <= ?
        ]], now)

        if cleanup_res ~= sqlite.DONE then
            tx_error = "clans.invite_failed"
            logs:write("error", string.format(
                "[services/clans/invite_create.lua] Не удалось удалить устаревшие ссылки. clan_id: %d, код: %s, ошибка: %s",
                    clan_id, tostring(cleanup_res), tostring(cleanup_err or sqlite:errmsg())))
            error(tx_error)
        end

        local count_stmt, count_err = sqlite:prepare([[
            SELECT COUNT(*)
            FROM clan_invites
            WHERE clan_id = ?
        ]])

        if not count_stmt then
            tx_error = "clans.invite_failed"
            logs:write("error", string.format(
                "[services/clans/invite_create.lua] Не удалось подготовить запрос количества. clan_id: %d, ошибка: %s",
                    clan_id, tostring(count_err or sqlite:errmsg())))
            error(tx_error)
        end

        count_stmt:bind_values(clan_id)
        count_stmt:step()

        local active = count_stmt:get_value(0)

        if type(active) ~= "number" or active >= MAX_ACTIVE then
            tx_error = "clans.invite_limit"
            logs:write("warning", string.format(
                "[services/clans/invite_create.lua] Слишком много активных ссылок. user_id: %d, clan_id: %d, active: %s",
                    user_id, clan_id, tostring(active)))
            error(tx_error)
        end

        local invite_token = uuid()

        local insert_res, insert_err = sqlite:execute([[
            INSERT INTO clan_invites (clan_id, token, creator_id, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?)
        ]], clan_id, invite_token, user_id, now, now + TTL)

        if insert_res ~= sqlite.DONE then
            tx_error = "clans.invite_failed"
            logs:write("error", string.format(
                "[services/clans/invite_create.lua] Не удалось создать ссылку. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(insert_res), tostring(insert_err or sqlite:errmsg())))
            error(tx_error)
        end

        token = invite_token
        expires_at = now + TTL
    end

    local ok, tx_err = transaction("services/clans/invite_create.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/invite_create.lua] Ссылка не создана. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.invite_failed"
    end

    logs:write("info", string.format(
        "[services/clans/invite_create.lua] Создана пригласительная ссылка. user_id: %d, clan_id: %d, срок: %d",
            user_id, clan_id, expires_at))

    return {
        token = token,
        expires_at = expires_at
    }
end

return create