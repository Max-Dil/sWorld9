-- game/services/bots/good/good_all.lua
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local good_all = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/good_all.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/good_all.lua] Инструмент good_all отклонён. user_id: %d, причина: bot.amount_invalid",
                user_id))
        return false, "bot.amount_invalid"
    end

    local amount = action.amount

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < good_constants.min_amount or amount > good_constants.max_amount then
        logs:write("warning",
            string.format("[services/bots/good/good_all.lua] Инструмент good_all отклонён. user_id: %d, amount: %s, причина: bot.amount_invalid",
                user_id, tostring(amount)))
        return false, "bot.amount_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/good_all.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local updated, set_err = user_set_key(user_id,
        "money = money + ?, energy = energy + ?, wood = wood + ?, stone = stone + ?, iron = iron + ?, gold = gold + ?",
        { amount, amount, amount, amount, amount, amount })

    if not updated then
        logs:write("error",
            string.format("[services/bots/good/good_all.lua] Не удалось выдать все ресурсы боту. user_id: %d, amount: %d, ошибка: %s",
                user_id, amount, tostring(set_err)))
        return false, set_err or "bots.good_failed"
    end

    local logged, log_err = good_log_action(bot_id, "good_all", { amount = amount })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/good_all.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/good_all.lua] Выданы все ресурсы боту. user_id: %d, bot_id: %d, amount: %d",
            user_id, bot_id, amount))

    return true
end

return good_all