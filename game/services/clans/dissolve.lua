-- game/services/clans/dissolve.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local purge_units = require("services.clans.purge_units")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local dissolve = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/dissolve.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local clan_id
    local pushes = {}
    local purged_cells = {}
    local tx_error

    local tx_callback = function ()
        local actor_stmt, actor_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not actor_stmt then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/dissolve.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local role = actor_stmt:get_value(1)

        if role ~= "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/dissolve.lua] Распустить клан может только глава. user_id: %d, роль: %s",
                    user_id, tostring(role)))
            error(tx_error)
        end

        local chat_stmt, chat_err = sqlite:prepare([[
            SELECT chat_conversation_id
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if not chat_stmt then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось подготовить запрос чата. clan_id: %d, ошибка: %s",
                    clan_id, tostring(chat_err or sqlite:errmsg())))
            error(tx_error)
        end

        chat_stmt:bind_values(clan_id)
        chat_stmt:step()

        local conversation_id = chat_stmt:get_value(0)

        local members_stmt, members_err = sqlite:prepare([[
            SELECT user_id, contribution, role
            FROM clan_members
            WHERE clan_id = ?
        ]])

        if not members_stmt then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось подготовить запрос участников. clan_id: %d, ошибка: %s",
                    clan_id, tostring(members_err or sqlite:errmsg())))
            error(tx_error)
        end

        members_stmt:bind_values(clan_id)

        local member_ids = {}
        local ex_ids = {}

        for row in members_stmt:nrows() do
            if type(row.user_id) == "number" and row.user_id % 1 == 0 then
                if row.role == "ex" then
                    ex_ids[#ex_ids + 1] = { row.user_id, type(row.contribution) == "number" and row.contribution or 0 }
                else
                    member_ids[#member_ids + 1] = { row.user_id, type(row.contribution) == "number" and row.contribution or 0 }
                end
            else
                logs:write("warning", string.format(
                    "[services/clans/dissolve.lua] Некорректная строка участника. clan_id: %d, user_id: %s",
                        clan_id, tostring(row.user_id)))
            end
        end

        for i = 1, #member_ids do
            local ok_purge, purge_err = purge_units(member_ids[i][1], clan_id)

            if ok_purge == nil then
                tx_error = purge_err or "clans.purge_failed"
                error(tx_error)
            end

            for j = 1, #ok_purge do
                purged_cells[#purged_cells + 1] = ok_purge[j]
            end

            logs:write("info", string.format(
                "[services/clans/dissolve.lua] Юниты участника и совкланов на территориях друг друга удалены. clan_id: %d, user_id: %d, удалено: %d",
                    clan_id, member_ids[i][1], #ok_purge))
        end

        for i = 1, #member_ids do
            local member_id = member_ids[i][1]
            local contribution = member_ids[i][2]

            if contribution > 0 then
                local refund_res, refund_err = sqlite:execute([[
                    UPDATE users
                    SET money = money + ?
                    WHERE id = ?
                ]], contribution, member_id)

                if refund_res ~= sqlite.DONE then
                    tx_error = "clans.dissolve_failed"
                    logs:write("error", string.format(
                        "[services/clans/dissolve.lua] Не удалось вернуть вклад. clan_id: %d, user_id: %d, вклад: %d, ошибка: %s",
                            clan_id, member_id, contribution, tostring(refund_err or sqlite:errmsg())))
                    error(tx_error)
                end
            end

            pushes[#pushes + 1] = member_id
        end

        for i = 1, #ex_ids do
            local ex_id = ex_ids[i][1]
            local contribution = ex_ids[i][2]

            if contribution > 0 then
                local refund_res, refund_err = sqlite:execute([[
                    UPDATE users
                    SET money = money + ?
                    WHERE id = ?
                ]], contribution, ex_id)

                if refund_res ~= sqlite.DONE then
                    tx_error = "clans.dissolve_failed"
                    logs:write("error", string.format(
                        "[services/clans/dissolve.lua] Не удалось вернуть вклад вышедшего. clan_id: %d, user_id: %d, вклад: %d, ошибка: %s",
                            clan_id, ex_id, contribution, tostring(refund_err or sqlite:errmsg())))
                    error(tx_error)
                end
            end

            pushes[#pushes + 1] = ex_id
        end

        local deleted_conv_members, dcm_err = sqlite:execute([[
            DELETE FROM conversation_members
            WHERE conversation_id = ?
        ]], conversation_id)

        if deleted_conv_members ~= sqlite.DONE then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить участников чата. clan_id: %d, conversation_id: %s, код: %s, ошибка: %s",
                    clan_id, tostring(conversation_id), tostring(deleted_conv_members), tostring(dcm_err or sqlite:errmsg())))
            error(tx_error)
        end

        local deleted_conversation, dc_err = sqlite:execute([[
            DELETE FROM conversations
            WHERE id = ?
        ]], conversation_id)

        if deleted_conversation ~= sqlite.DONE then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить диалог чата. clan_id: %d, conversation_id: %s, код: %s, ошибка: %s",
                    clan_id, tostring(conversation_id), tostring(deleted_conversation), tostring(dc_err or sqlite:errmsg())))
            error(tx_error)
        end

        local deleted_quests, dq_err = sqlite:execute([[
            DELETE FROM clan_quests
            WHERE clan_id = ?
        ]], clan_id)

        if deleted_quests ~= sqlite.DONE then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить квесты. clan_id: %d, код: %s, ошибка: %s",
                    clan_id, tostring(deleted_quests), tostring(dq_err or sqlite:errmsg())))
            error(tx_error)
        end

        local deleted_bans, db_err = sqlite:execute([[
            DELETE FROM clan_bans
            WHERE clan_id = ?
        ]], clan_id)

        if deleted_bans ~= sqlite.DONE then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить бан-лист. clan_id: %d, код: %s, ошибка: %s",
                    clan_id, tostring(deleted_bans), tostring(db_err or sqlite:errmsg())))
            error(tx_error)
        end

        local deleted_members, dm_err = sqlite:execute([[
            DELETE FROM clan_members
            WHERE clan_id = ?
        ]], clan_id)

        if deleted_members ~= sqlite.DONE then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить состав. clan_id: %d, код: %s, ошибка: %s",
                    clan_id, tostring(deleted_members), tostring(dm_err or sqlite:errmsg())))
            error(tx_error)
        end

        local deleted_clan, dcl_err = sqlite:execute([[
            DELETE FROM clans
            WHERE id = ? AND leader_id = ?
        ]], clan_id, user_id)

        if deleted_clan ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.dissolve_failed"
            logs:write("error", string.format(
                "[services/clans/dissolve.lua] Не удалось удалить клан. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(deleted_clan), tostring(dcl_err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/dissolve.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/dissolve.lua] Роспуск не выполнен. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.dissolve_failed"
    end

    for i = 1, #purged_cells do
        local cell = grid_get(purged_cells[i].x, purged_cells[i].y)

        if cell then
            messages.send_visible("cell_update", cell, purged_cells[i].x, purged_cells[i].y)
        end
    end

    for i = 1, #pushes do
        messages.send(pushes[i], { type = "user_get_data" })
    end

    logs:write("info", string.format(
        "[services/clans/dissolve.lua] Клан распущен. user_id: %d, clan_id: %d",
            user_id, clan_id))

    return clan_id
end

return dissolve