-- game/services/clans/unban.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")

local unban = function (user_id, target_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/unban.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/unban.lua] Некорректный id цели. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        return nil, "clans.target_invalid"
    end

    local clan_id
    local tx_error

    local tx_callback = function ()
        local actor_stmt, actor_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not actor_stmt then
            tx_error = "clans.unban_failed"
            logs:write("error", string.format(
                "[services/clans/unban.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/unban.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local role = actor_stmt:get_value(1)

        if role ~= "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/unban.lua] Разбанить может только глава. user_id: %d, роль: %s",
                    user_id, tostring(role)))
            error(tx_error)
        end

        local deleted, delete_err = sqlite:execute([[
            DELETE FROM clan_bans
            WHERE clan_id = ? AND user_id = ?
        ]], clan_id, target_id)

        if deleted ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.ban_not_found"
            logs:write("warning", string.format(
                "[services/clans/unban.lua] Запись бана не найдена. user_id: %d, target_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, clan_id, tostring(deleted), tostring(delete_err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/unban.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/unban.lua] Разбан не выполнен. user_id: %d, target_id: %s, ошибка: %s",
                user_id, tostring(target_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.unban_failed"
    end

    logs:write("info", string.format(
        "[services/clans/unban.lua] Игрок разбанен. user_id: %d, target_id: %d, clan_id: %d",
            user_id, target_id, clan_id))

    return {
        clan_id = clan_id,
        target_id = target_id
    } -- TODO: проверить реально ли эти данные нужны клиенту
end

return unban