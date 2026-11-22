-- game/services/clans/kick.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local purge_units = require("services.clans.purge_units")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local USER_GET_DATA = { type = "user_get_data" }

local kick = function (user_id, target_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/kick.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/kick.lua] Некорректный id цели. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        return nil, "clans.target_invalid"
    end

    if target_id == user_id then
        logs:write("warning", string.format(
            "[services/clans/kick.lua] Попытка выгнать самого себя. user_id: %d",
                user_id))
        return nil, "clans.target_invalid"
    end

    local clan_id
    local purged
    local tx_error

    local tx_callback = function ()
        local actor_stmt, actor_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not actor_stmt then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось подготовить запрос актора. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/kick.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local actor_role = actor_stmt:get_value(1)

        if actor_role ~= "leader" and actor_role ~= "deputy" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/kick.lua] Нет прав на выгнание. user_id: %d, роль: %s",
                    user_id, tostring(actor_role)))
            error(tx_error)
        end

        local target_stmt, target_err = sqlite:prepare([[
            SELECT role, contribution
            FROM clan_members
            WHERE clan_id = ? AND user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not target_stmt then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось подготовить запрос цели. user_id: %d, target_id: %d, ошибка: %s",
                    user_id, target_id, tostring(target_err or sqlite:errmsg())))
            error(tx_error)
        end

        target_stmt:bind_values(clan_id, target_id)

        if target_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.target_not_found"
            logs:write("warning", string.format(
                "[services/clans/kick.lua] Цель не состоит в клане. user_id: %d, target_id: %d, clan_id: %d",
                    user_id, target_id, clan_id))
            error(tx_error)
        end

        local target_role = target_stmt:get_value(0)
        local contribution = target_stmt:get_value(1)

        if target_role == "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/kick.lua] Нельзя выгнать главу. user_id: %d, target_id: %d",
                    user_id, target_id))
            error(tx_error)
        end

        if target_role == "deputy" and actor_role ~= "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/kick.lua] Заместителя может выгнать только глава. user_id: %d, target_id: %d",
                    user_id, target_id))
            error(tx_error)
        end

        local chat_stmt, chat_err = sqlite:prepare([[
            SELECT chat_conversation_id
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if not chat_stmt then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось подготовить запрос чата. clan_id: %d, ошибка: %s",
                    clan_id, tostring(chat_err or sqlite:errmsg())))
            error(tx_error)
        end

        chat_stmt:bind_values(clan_id)
        chat_stmt:step()

        local conversation_id = chat_stmt:get_value(0)

        local ok_purge, purge_err = purge_units(target_id, clan_id)

        if ok_purge == nil then
            tx_error = purge_err or "clans.purge_failed"
            error(tx_error)
        end

        purged = ok_purge

        if type(contribution) == "number" and contribution > 0 then
            local refund_res, refund_err = sqlite:execute([[
                UPDATE users
                SET money = money + ?
                WHERE id = ?
            ]], contribution, target_id)

            if refund_res ~= sqlite.DONE then
                tx_error = "clans.kick_failed"
                logs:write("error", string.format(
                    "[services/clans/kick.lua] Не удалось вернуть вклад. user_id: %d, target_id: %d, вклад: %s, ошибка: %s",
                        user_id, target_id, tostring(contribution), tostring(refund_err or sqlite:errmsg())))
                error(tx_error)
            end
        end

        local deleted, delete_err = sqlite:execute([[
            DELETE FROM clan_members
            WHERE clan_id = ? AND user_id = ? AND role != 'ex'
        ]], clan_id, target_id)

        if deleted ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось удалить участника. user_id: %d, target_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, tostring(deleted), tostring(delete_err or sqlite:errmsg())))
            error(tx_error)
        end

        local banned, ban_err = sqlite:execute([[
            INSERT INTO clan_bans (clan_id, user_id, kicker_id, banned_at)
            VALUES (?, ?, ?, ?)
        ]], clan_id, target_id, user_id, os.time())

        if banned ~= sqlite.DONE then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось занести в бан-лист. user_id: %d, target_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, tostring(banned), tostring(ban_err or sqlite:errmsg())))
            error(tx_error)
        end

        local conv_res, conv_err = sqlite:execute([[
            DELETE FROM conversation_members
            WHERE conversation_id = ? AND user_id = ?
        ]], conversation_id, target_id)

        if conv_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.kick_failed"
            logs:write("error", string.format(
                "[services/clans/kick.lua] Не удалось удалить из чата клана. user_id: %d, target_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, tostring(conv_res), tostring(conv_err or sqlite:errmsg())))
            error(tx_error)
        end

        logs:write("info", string.format(
            "[services/clans/kick.lua] Юниты исключённого и совкланов на территориях друг друга удалены. user_id: %d, clan_id: %d, удалено: %d",
                user_id, clan_id, #purged))
    end

    local ok, tx_err = transaction("services/clans/kick.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/kick.lua] Выгнание не выполнено. user_id: %d, target_id: %s, ошибка: %s",
                user_id, tostring(target_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.kick_failed"
    end

    for i = 1, #purged do
        local cell = grid_get(purged[i].x, purged[i].y)

        if cell then
            messages.send_visible("cell_update", cell, purged[i].x, purged[i].y)
        end
    end

    messages.send(target_id, USER_GET_DATA)

    local notified = { [target_id] = true }

    for i = 1, #purged do
        local owner = purged[i].army_id

        if type(owner) == "number" and owner % 1 == 0 and not notified[owner] then
            notified[owner] = true
            messages.send(owner, USER_GET_DATA)
        end
    end

    logs:write("info", string.format(
        "[services/clans/kick.lua] Игрок выгнан из клана. user_id: %d, target_id: %d, clan_id: %d",
            user_id, target_id, clan_id))

    return {
        clan_id = clan_id,
        target_id = target_id
    }
end

return kick