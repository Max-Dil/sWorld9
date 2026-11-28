-- game/services/clans/leave.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local purge_units = require("services.clans.purge_units")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local leave = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/leave.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local clan_id
    local purged
    local tx_error

    local tx_callback = function ()
        local member_stmt, member_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.leave_failed"
            logs:write("error", string.format(
                "[services/clans/leave.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(user_id)

        if member_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/leave.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = member_stmt:get_value(0)
        local role = member_stmt:get_value(1)

        if role == "leader" then
            tx_error = "clans.leader_leave"
            logs:write("warning", string.format(
                "[services/clans/leave.lua] Глава не может выйти без передачи главы. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local chat_stmt, chat_err = sqlite:prepare([[
            SELECT chat_conversation_id
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if not chat_stmt then
            tx_error = "clans.leave_failed"
            logs:write("error", string.format(
                "[services/clans/leave.lua] Не удалось подготовить запрос чата. clan_id: %d, ошибка: %s",
                    clan_id, tostring(chat_err or sqlite:errmsg())))
            error(tx_error)
        end

        chat_stmt:bind_values(clan_id)
        chat_stmt:step()

        local conversation_id = chat_stmt:get_value(0)

        local ok_purge, purge_err = purge_units(user_id, clan_id)

        if ok_purge == nil then
            tx_error = purge_err or "clans.purge_failed"
            error(tx_error)
        end

        purged = ok_purge

        local updated, update_err = sqlite:execute([[
            UPDATE clan_members
            SET role = 'ex'
            WHERE clan_id = ? AND user_id = ? AND role != 'ex'
        ]], clan_id, user_id)

        if updated ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.leave_failed"
            logs:write("error", string.format(
                "[services/clans/leave.lua] Не удалось выйти из клана. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(updated), tostring(update_err or sqlite:errmsg())))
            error(tx_error)
        end

        local conv_res, conv_err = sqlite:execute([[
            DELETE FROM conversation_members
            WHERE conversation_id = ? AND user_id = ?
        ]], conversation_id, user_id)

        if conv_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.leave_failed"
            logs:write("error", string.format(
                "[services/clans/leave.lua] Не удалось удалить из чата клана. user_id: %d, conversation_id: %s, код: %s, ошибка: %s",
                    user_id, tostring(conversation_id), tostring(conv_res), tostring(conv_err or sqlite:errmsg())))
            error(tx_error)
        end

        logs:write("info", string.format(
            "[services/clans/leave.lua] Юниты вышедшего и совкланов на территориях друг друга удалены. user_id: %d, clan_id: %d, удалено: %d",
                user_id, clan_id, #purged))
    end

    local ok, tx_err = transaction("services/clans/leave.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/leave.lua] Выход не выполнен. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.leave_failed"
    end

    for i = 1, #purged do
        local cell = grid_get(purged[i].x, purged[i].y)

        if cell then
            messages.send_visible("cell_update", cell, purged[i].x, purged[i].y)
        end
    end

    local notified = {}

    for i = 1, #purged do
        local owner = purged[i].army_id

        if type(owner) == "number" and owner % 1 == 0 and not notified[owner] then
            notified[owner] = true
            messages.send(owner, ws_constants.user_get_data)
        end
    end

    logs:write("info", string.format(
        "[services/clans/leave.lua] Игрок вышел из клана. user_id: %d, clan_id: %d",
            user_id, clan_id))

    return clan_id
end

return leave