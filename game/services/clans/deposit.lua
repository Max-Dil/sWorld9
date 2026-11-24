-- game/services/clans/deposit.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local quest_progress = require("services.quests.progress")

local deposit = function (user_id, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/deposit.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[services/clans/deposit.lua] Некорректная сумма вклада. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        return nil, "clans.amount_invalid"
    end

    local clan_id
    local bank
    local contribution
    local tx_error

    local tx_callback = function ()
        local member_stmt, member_err = sqlite:prepare([[
            SELECT clan_id
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.deposit_failed"
            logs:write("error", string.format(
                "[services/clans/deposit.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(user_id)

        if member_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/deposit.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = member_stmt:get_value(0)

        local paid, pay_err = user_pay(user_id, { money = amount }, 1)

        if not paid then
            tx_error = pay_err or "clans.deposit_failed"
            error(tx_error)
        end

        local bank_res, bank_err = sqlite:execute([[
            UPDATE clans
            SET bank = bank + ?
            WHERE id = ?
        ]], amount, clan_id)

        if bank_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.deposit_failed"
            logs:write("error", string.format(
                "[services/clans/deposit.lua] Не удалось пополнить казну. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(bank_res), tostring(bank_err or sqlite:errmsg())))
            error(tx_error)
        end

        local contrib_res, contrib_err = sqlite:execute([[
            UPDATE clan_members
            SET contribution = contribution + ?
            WHERE clan_id = ? AND user_id = ? AND role != 'ex'
        ]], amount, clan_id, user_id)

        if contrib_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "clans.deposit_failed"
            logs:write("error", string.format(
                "[services/clans/deposit.lua] Не удалось обновить вклад. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(contrib_res), tostring(contrib_err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/deposit.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/deposit.lua] Вклад не внесён. user_id: %d, amount: %s, ошибка: %s",
                user_id, tostring(amount), tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.deposit_failed"
    end

    local clan_stmt, clan_err = sqlite:prepare([[
        SELECT bank
        FROM clans
        WHERE id = ?
        LIMIT 1
    ]])

    if clan_stmt then
        clan_stmt:bind_values(clan_id)

        if clan_stmt:step() == sqlite.ROW then
            bank = clan_stmt:get_value(0)
        end
    end

    local contrib_stmt, contrib_err2 = sqlite:prepare([[
        SELECT contribution
        FROM clan_members
        WHERE clan_id = ? AND user_id = ?
        LIMIT 1
    ]])

    if contrib_stmt then
        contrib_stmt:bind_values(clan_id, user_id)

        if contrib_stmt:step() == sqlite.ROW then
            contribution = contrib_stmt:get_value(0)
        end
    end

    logs:write("info", string.format(
        "[services/clans/deposit.lua] Вклад внесён. user_id: %d, clan_id: %d, amount: %d",
            user_id, clan_id, amount))

    quest_progress.add(user_id, "clan_deposit", amount)

    return {
        clan_id = clan_id,
        bank = type(bank) == "number" and bank or nil,
        contribution = type(contribution) == "number" and contribution or nil
    } -- TODO: проверить реально ли эти данные нужны клиенту
end

return deposit