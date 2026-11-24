-- game/services/market/instant_sell.lua
local logs = require("luhtp.logs")
local resource_type_id = require("states.resource.type_id")
local resource_price = require("states.resource.price")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_fields = require("services.user.fields")
local transaction = require("services.transaction")
local progress = require("services.clans.progress")
local quest_progress = require("services.quests.progress")

local names = { "wood", "stone", "iron", "gold" } -- TODO: заменить таблицой из states

local instant_sell = function (user_id, amounts)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/market/instant_sell.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(amounts) ~= "table" then
        logs:write("warning", string.format(
            "[services/market/instant_sell.lua] Некорректные количества ресурсов. user_id: %d, тип: %s",
                user_id, type(amounts)))
        return nil, "market.amounts_invalid"
    end

    local need = {}
    local total = 0

    for i = 1, #names do
        local name = names[i]
        local value = amounts[name]

        if value ~= nil then
            if type(value) ~= "number" or value % 1 ~= 0 or value < 0 or value > 1000000000 then
                logs:write("warning", string.format(
                    "[services/market/instant_sell.lua] Некорректное количество ресурса. user_id: %d, ресурс: %s, значение: %s",
                        user_id, name, tostring(value)))
                return nil, "market.amount_invalid"
            end

            if value > 0 then
                need[name] = value
                total = total + value * resource_price[resource_type_id[name]]
            end
        end
    end

    if next(need) == nil then
        logs:write("warning", string.format(
            "[services/market/instant_sell.lua] Нечего продавать. user_id: %d",
                user_id))
        return nil, "market.nothing_to_sell"
    end

    local earned = math.floor(total)

    local row, err = user_get_key(user_id, "money, limit_money", true)

    if not row then
        logs:write("error", string.format(
            "[services/market/instant_sell.lua] Данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.player_not_found"
    end

    local money, money_limit = row[1], row[2]

    if type(money) ~= "number" or money < 0
        or type(money_limit) ~= "number" or money_limit < 0 then
        logs:write("error", string.format(
            "[services/market/instant_sell.lua] Некорректные монеты игрока. user_id: %d, money: %s, limit_money: %s",
                user_id, tostring(money), tostring(money_limit)))
        return nil, "common.execute_failed"
    end

    if money + earned > money_limit then
        logs:write("warning", string.format(
            "[services/market/instant_sell.lua] Превышен лимит монет. user_id: %d, money: %d, limit: %d, заработок: %d",
                user_id, money, money_limit, earned))
        return nil, "market.money_limit"
    end

    local tx_error
    local tx_callback = function ()
        local paid, pay_err = user_pay(user_id, need, 1)

        if not paid then
            tx_error = pay_err or "market.instant_failed"
            error(tx_error)
        end

        local ok_money, money_err = user_set_key(user_id, user_fields.add[resource_type_id.money], { earned })

        if not ok_money then
            tx_error = money_err or "user.update_failed"
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/market/instant_sell.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/market/instant_sell.lua] Мгновенная продажа не выполнена. user_id: %d, заработок: %d, ошибка: %s",
                user_id, earned, tostring(tx_error or tx_err)))
        return nil, tx_error or "market.instant_failed"
    end

    local pieces = 0

    for _, value in pairs(need) do
        pieces = pieces + value
    end

    progress.add(user_id, "instant_sell", pieces)

    for name, value in pairs(need) do
        quest_progress.add(user_id, "instant_sell_" .. name, value)
    end

    quest_progress.add(user_id, "instant_sell_any", pieces)

    -- TODO: ради логов так нагружать gc не надо
    local parts = {}
    for name, value in pairs(need) do
        parts[#parts + 1] = name .. ": " .. tostring(value)
    end

    logs:write("info", string.format(
        "[services/market/instant_sell.lua] Мгновенная продажа выполнена. user_id: %d, %s, заработок: %d",
            user_id, table.concat(parts, ", "), earned))

    return earned
end

return instant_sell