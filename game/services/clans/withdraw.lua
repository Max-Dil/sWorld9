-- game/services/clans/withdraw.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")

local withdraw = function (user_id, clan_id, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/withdraw.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/withdraw.lua] Некорректный id клана. user_id: %d, clan_id: %s",
                user_id, tostring(clan_id)))
        return nil, "clans.clan_invalid"
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[services/clans/withdraw.lua] Некорректная сумма вывода. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        return nil, "clans.amount_invalid"
    end

    local new_bank
    local new_contribution
    local tx_error

    local tx_callback = function ()
        local clan_stmt, clan_err = sqlite:prepare([[
            SELECT 1
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if not clan_stmt then
            tx_error = "clans.withdraw_failed"
            logs:write("error", string.format(
                "[services/clans/withdraw.lua] Не удалось подготовить запрос клана. user_id: %d, clan_id: %d, ошибка: %s",
                    user_id, clan_id, tostring(clan_err or sqlite:errmsg())))
            error(tx_error)
        end

        clan_stmt:bind_values(clan_id)

        if clan_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_found"
            logs:write("warning", string.format(
                "[services/clans/withdraw.lua] Клан не найден. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local member_stmt, member_err = sqlite:prepare([[
            SELECT role, contribution
            FROM clan_members
            WHERE clan_id = ? AND user_id = ?
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.withdraw_failed"
            logs:write("error", string.format(
                "[services/clans/withdraw.lua] Не удалось подготовить запрос вклада. user_id: %d, clan_id: %d, ошибка: %s",
                    user_id, clan_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(clan_id, user_id)

        if member_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.withdraw_invalid"
            logs:write("warning", string.format(
                "[services/clans/withdraw.lua] Запись вклада не найдена. user_id: %d, clan_id: %d",
                    user_id, clan_id))
            error(tx_error)
        end

        local role = member_stmt:get_value(0)
        local contribution = member_stmt:get_value(1)

        if type(role) ~= "string" or type(contribution) ~= "number" or contribution < 0 then
            tx_error = "clans.withdraw_failed"
            logs:write("error", string.format(
                "[services/clans/withdraw.lua] Некорректные данные вклада. user_id: %d, clan_id: %d, роль: %s, вклад: %s",
                    user_id, clan_id, tostring(role), tostring(contribution)))
            error(tx_error)
        end

        if role == "ex" then
            local active_stmt, active_err = sqlite:prepare([[
                SELECT 1
                FROM clan_members
                WHERE user_id = ? AND role != 'ex'
                LIMIT 1
            ]])

            if not active_stmt then
                tx_error = "clans.withdraw_failed"
                logs:write("error", string.format(
                    "[services/clans/withdraw.lua] Не удалось подготовить запрос активного членства. user_id: %d, ошибка: %s",
                        user_id, tostring(active_err or sqlite:errmsg())))
                error(tx_error)
            end

            active_stmt:bind_values(user_id)

            if active_stmt:step() == sqlite.ROW then
                tx_error = "clans.withdraw_member_only"
                logs:write("warning", string.format(
                    "[services/clans/withdraw.lua] Игрок состоит в другом клане. user_id: %d, clan_id: %d",
                        user_id, clan_id))
                error(tx_error)
            end
        end

        if contribution < amount then
            tx_error = "clans.withdraw_invalid"
            logs:write("warning", string.format(
                "[services/clans/withdraw.lua] Сумма вывода больше вклада. user_id: %d, clan_id: %d, вклад: %d, amount: %d",
                    user_id, clan_id, contribution, amount))
            error(tx_error)
        end

        local paid, pay_err = user_pay(user_id, nil, 1)

        if not paid then
            tx_error = pay_err or "clans.withdraw_failed"
            error(tx_error)
        end

        local bank_res, bank_err = sqlite:execute([[
            UPDATE clans
            SET bank = bank - ?
            WHERE id = ?
        ]], amount, clan_id)

        if bank_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.withdraw_failed"
            logs:write("error", string.format(
                "[services/clans/withdraw.lua] Не удалось уменьшить казну. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(bank_res), tostring(bank_err or sqlite:errmsg())))
            error(tx_error)
        end

        local refund_res, refund_err = sqlite:execute([[
            UPDATE users
            SET money = money + ?
            WHERE id = ?
        ]], amount, user_id)

        if refund_res ~= sqlite.DONE then
            tx_error = "clans.withdraw_failed"
            logs:write("error", string.format(
                "[services/clans/withdraw.lua] Не удалось начислить монеты. user_id: %d, amount: %d, ошибка: %s",
                    user_id, amount, tostring(refund_err or sqlite:errmsg())))
            error(tx_error)
        end

        new_contribution = contribution - amount

        if new_contribution == 0 and role == "ex" then
            local deleted, delete_err = sqlite:execute([[
                DELETE FROM clan_members
                WHERE clan_id = ? AND user_id = ? AND role = 'ex'
            ]], clan_id, user_id)

            if deleted ~= sqlite.DONE or sqlite:changes() ~= 1 then
                tx_error = "clans.withdraw_failed"
                logs:write("error", string.format(
                    "[services/clans/withdraw.lua] Не удалось удалить нулевой вклад. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                        user_id, clan_id, tostring(deleted), tostring(delete_err or sqlite:errmsg())))
                error(tx_error)
            end
        else
            local updated, update_err = sqlite:execute([[
                UPDATE clan_members
                SET contribution = contribution - ?
                WHERE clan_id = ? AND user_id = ?
            ]], amount, clan_id, user_id)

            if updated ~= sqlite.DONE or sqlite:changes() ~= 1 then
                tx_error = "clans.withdraw_failed"
                logs:write("error", string.format(
                    "[services/clans/withdraw.lua] Не удалось уменьшить вклад. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                        user_id, clan_id, tostring(updated), tostring(update_err or sqlite:errmsg())))
                error(tx_error)
            end
        end

        local bank_stmt, bank_stmt_err = sqlite:prepare([[
            SELECT bank
            FROM clans
            WHERE id = ?
            LIMIT 1
        ]])

        if bank_stmt then
            bank_stmt:bind_values(clan_id)

            if bank_stmt:step() == sqlite.ROW then
                new_bank = bank_stmt:get_value(0)
            end
        end
    end

    local ok, tx_err = transaction("services/clans/withdraw.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/withdraw.lua] Вывод не выполнен. user_id: %d, clan_id: %s, amount: %s, ошибка: %s",
                user_id, tostring(clan_id), tostring(amount), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.withdraw_failed"
    end

    logs:write("info", string.format(
        "[services/clans/withdraw.lua] Вклад выведен. user_id: %d, clan_id: %d, amount: %d",
            user_id, clan_id, amount))

    return {
        clan_id = clan_id,
        bank = type(new_bank) == "number" and new_bank or nil,
        contribution = new_contribution
    }
end

return withdraw