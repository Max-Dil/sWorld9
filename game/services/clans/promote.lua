-- game/services/clans/promote.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local promote = function (user_id, target_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/promote.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/promote.lua] Некорректный id цели. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        return nil, "clans.target_invalid"
    end

    if target_id == user_id then
        logs:write("warning", string.format(
            "[services/clans/promote.lua] Глава не может назначить заместителем самого себя. user_id: %d",
                user_id))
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
            tx_error = "clans.promote_failed"
            logs:write("error", string.format(
                "[services/clans/promote.lua] Не удалось подготовить запрос актора. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/promote.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local actor_role = actor_stmt:get_value(1)

        if actor_role ~= "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/promote.lua] Назначить заместителя может только глава. user_id: %d, роль: %s",
                    user_id, tostring(actor_role)))
            error(tx_error)
        end

        local target_stmt, target_err = sqlite:prepare([[
            SELECT role
            FROM clan_members
            WHERE clan_id = ? AND user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not target_stmt then
            tx_error = "clans.promote_failed"
            logs:write("error", string.format(
                "[services/clans/promote.lua] Не удалось подготовить запрос цели. user_id: %d, target_id: %d, ошибка: %s",
                    user_id, target_id, tostring(target_err or sqlite:errmsg())))
            error(tx_error)
        end

        target_stmt:bind_values(clan_id, target_id)

        if target_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.target_not_found"
            logs:write("warning", string.format(
                "[services/clans/promote.lua] Цель не состоит в клане. user_id: %d, target_id: %d, clan_id: %d",
                    user_id, target_id, clan_id))
            error(tx_error)
        end

        local target_role = target_stmt:get_value(0)

        if target_role ~= "member" then
            tx_error = "clans.target_role_invalid"
            logs:write("warning", string.format(
                "[services/clans/promote.lua] Некорректная роль цели. user_id: %d, target_id: %d, роль: %s",
                    user_id, target_id, tostring(target_role)))
            error(tx_error)
        end

        local updated, update_err = sqlite:execute([[
            UPDATE clan_members
            SET role = 'deputy'
            WHERE clan_id = ? AND user_id = ? AND role = 'member'
        ]], clan_id, target_id)

        if updated ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.promote_failed"
            logs:write("error", string.format(
                "[services/clans/promote.lua] Не удалось назначить заместителя. user_id: %d, target_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, tostring(updated), tostring(update_err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/promote.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/promote.lua] Назначение не выполнено. user_id: %d, target_id: %s, ошибка: %s",
                user_id, tostring(target_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.promote_failed"
    end

    messages.send(target_id, ws_constants.user_get_data)

    logs:write("info", string.format(
        "[services/clans/promote.lua] Назначен заместитель. user_id: %d, target_id: %d, clan_id: %d",
            user_id, target_id, clan_id))

    return {
        clan_id = clan_id,
        target_id = target_id
    } -- TODO: проверить реально ли эти данные нужны клиенту
end

return promote