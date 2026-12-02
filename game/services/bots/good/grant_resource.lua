-- game/services/bots/good/grant_resource.lua
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local grant_resource = function (user_id, action, column, action_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(column) ~= "string" or #column == 0 then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Некорректная колонка ресурса. user_id: %d, column: %s",
                user_id, tostring(column)))
        return false, "bots.good_failed"
    end

    if type(action_id) ~= "string" or #action_id == 0 then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Некорректный action_id. user_id: %d, action_id: %s",
                user_id, tostring(action_id)))
        return false, "bots.action_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Инструмент %s отклонён. user_id: %d, причина: bot.amount_invalid",
                action_id, user_id))
        return false, "bot.amount_invalid"
    end

    local amount = action.amount

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < good_constants.min_amount or amount > good_constants.max_amount then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Инструмент %s отклонён. user_id: %d, amount: %s, причина: bot.amount_invalid",
                action_id, user_id, tostring(amount)))
        return false, "bot.amount_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/grant_resource.lua] Действие читерского инструмента без бота отклонено. user_id: %d, action_id: %s, ошибка: %s",
                user_id, action_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local updated, set_err = user_set_key(user_id, column .. " = " .. column .. " + ?", amount)

    if not updated then
        logs:write("error",
            string.format("[services/bots/good/grant_resource.lua] Не удалось выдать ресурс боту. user_id: %d, колонка: %s, amount: %d, ошибка: %s",
                user_id, column, amount, tostring(set_err)))
        return false, set_err or "bots.good_failed"
    end

    local logged, log_err = good_log_action(bot_id, action_id, { amount = amount })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/grant_resource.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, action_id: %s, ошибка: %s",
                user_id, bot_id, action_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/grant_resource.lua] Выдан ресурс боту. user_id: %d, bot_id: %d, колонка: %s, amount: %d",
            user_id, bot_id, column, amount))

    return true
end

return grant_resource