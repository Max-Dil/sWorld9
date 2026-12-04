-- game/services/clans/join.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local quest_progress_add = require("services.quests.progress.add")

local join = function (user_id, clan_id, via_invite)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/join.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/join.lua] Некорректный id клана. user_id: %d, clan_id: %s",
                user_id, tostring(clan_id)))
        return nil, "clans.clan_invalid"
    end

    local tx_error

    local tx_callback = function ()
        local clan_stmt, clan_err = sqlite:prepare([[
            SELECT chat_conversation_id, private
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if not clan_stmt then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось подготовить запрос клана. user_id: %d, clan_id: %d, ошибка: %s",
                    user_id, clan_id, tostring(clan_err or sqlite:errmsg())))
            error(tx_error)
        end

        clan_stmt:bind_values(clan_id)

        if clan_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_found"
            logs:write("warning", string.format(
                "[services/clans/join.lua] Клан не найден. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local conversation_id = clan_stmt:get_value(0)
        local private = clan_stmt:get_value(1)

        if private == 1 and via_invite ~= true then
            tx_error = "clans.private_clan"
            logs:write("warning", string.format(
                "[services/clans/join.lua] Клан приватный, вход только по приглашению. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local member_stmt, member_err = sqlite:prepare([[
            SELECT 1
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(user_id)

        if member_stmt:step() == sqlite.ROW then
            tx_error = "clans.already_in_clan"
            logs:write("warning", string.format(
                "[services/clans/join.lua] Игрок уже состоит в клане. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local ban_stmt, ban_err = sqlite:prepare([[
            SELECT 1
            FROM clan_bans
            WHERE clan_id = ? AND user_id = ?
            LIMIT 1
        ]])

        if not ban_stmt then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось подготовить запрос бана. user_id: %d, clan_id: %d, ошибка: %s",
                    user_id, clan_id, tostring(ban_err or sqlite:errmsg())))
            error(tx_error)
        end

        ban_stmt:bind_values(clan_id, user_id)

        if ban_stmt:step() == sqlite.ROW then
            tx_error = "clans.banned"
            logs:write("warning", string.format(
                "[services/clans/join.lua] Игрок в бан-листе клана. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local count_stmt, count_err = sqlite:prepare([[
            SELECT COUNT(*)
            FROM clan_members
            WHERE clan_id = ? AND role != 'ex'
        ]])

        if not count_stmt then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось подготовить запрос количества. clan_id: %d, ошибка: %s",
                    clan_id, tostring(count_err or sqlite:errmsg())))
            error(tx_error)
        end

        count_stmt:bind_values(clan_id)
        count_stmt:step()

        local members = count_stmt:get_value(0)

        if type(members) ~= "number" or members >= 20 then
            tx_error = "clans.limit_members"
            logs:write("warning", string.format(
                "[services/clans/join.lua] Клан полон. user_id: %d, clan_id: %d, members: %s",
                    user_id, clan_id, tostring(members)))
            error(tx_error)
        end

        local now = os.time()

        local updated, update_err = sqlite:execute([[
            UPDATE clan_members
            SET role = 'member', joined_at = ?
            WHERE clan_id = ? AND user_id = ? AND role = 'ex'
        ]], now, clan_id, user_id)

        if updated ~= sqlite.DONE then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось восстановить прежний вклад. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(updated), tostring(update_err or sqlite:errmsg())))
            error(tx_error)
        end

        if sqlite:changes() == 1 then
        else
            local inserted, insert_err = sqlite:execute([[
                INSERT INTO clan_members (clan_id, user_id, role, contribution, joined_at)
                VALUES (?, ?, 'member', 0, ?)
            ]], clan_id, user_id, now)

            if inserted ~= sqlite.DONE then
                tx_error = "clans.join_failed"
                logs:write("error", string.format(
                    "[services/clans/join.lua] Не удалось добавить участника. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                        user_id, clan_id, tostring(inserted), tostring(insert_err or sqlite:errmsg())))
                error(tx_error)
            end
        end

        local conv_res, conv_ins_err = sqlite:execute([[
            INSERT INTO conversation_members (conversation_id, user_id)
            VALUES (?, ?)
        ]], conversation_id, user_id)

        if conv_res ~= sqlite.DONE then
            tx_error = "clans.join_failed"
            logs:write("error", string.format(
                "[services/clans/join.lua] Не удалось добавить в чат клана. user_id: %d, conversation_id: %s, код: %s, ошибка: %s",
                    user_id, tostring(conversation_id), tostring(conv_res), tostring(conv_ins_err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/join.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/join.lua] Вступление не выполнено. user_id: %d, clan_id: %s, ошибка: %s",
                user_id, tostring(clan_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.join_failed"
    end

    logs:write("info", string.format(
        "[services/clans/join.lua] Игрок вступил в клан. user_id: %d, clan_id: %d",
            user_id, clan_id))

    quest_progress_add(user_id, "join_clan", 1)

    return clan_id
end

return join