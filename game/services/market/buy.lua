-- game/services/market/buy.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local resource_type_id = require("states.resource.type_id")
local resource_id_type = require("states.resource.id_type")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_fields = require("services.user.fields.constants")
local transaction = require("services.transaction")
local quest_progress_add = require("services.quests.progress.add")

local buy = function (buyer_id, lot_id, amount)
    if type(buyer_id) ~= "number" or buyer_id % 1 ~= 0 or buyer_id == 0 then
        logs:write("warning", string.format(
            "[services/market/buy.lua] Некорректный id покупателя. buyer_id: %s",
                tostring(buyer_id)))
        return nil, "user.id_invalid"
    end

    if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1 then
        logs:write("warning", string.format(
            "[services/market/buy.lua] Некорректный id лота. buyer_id: %d, lot_id: %s",
                buyer_id, tostring(lot_id)))
        return nil, "market.lot_invalid"
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[services/market/buy.lua] Некорректное количество товара. buyer_id: %d, amount: %s",
                buyer_id, tostring(amount)))
        return nil, "market.amount_invalid"
    end

    local remaining, tx_error, resource_id
    local tx_callback = function ()
        local stmt = sqlite:prepare([[
            SELECT seller_id, resource_id, price, amount
            FROM market_lots
            WHERE id = ?
        ]])

        if not stmt then
            tx_error = "market.buy_failed"
            logs:write("error", string.format(
                "[services/market/buy.lua] Не удалось подготовить запрос лота. buyer_id: %d, ошибка: %s",
                    buyer_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(lot_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "market.lot_not_found"
            logs:write("warning", string.format(
                "[services/market/buy.lua] Лот не найден. buyer_id: %d, lot_id: %d",
                    buyer_id, lot_id))
            error(tx_error)
        end

        local seller_id = stmt:get_value(0)
        resource_id = stmt:get_value(1)
        local price, lot_amount = stmt:get_value(2), stmt:get_value(3)

        if seller_id == buyer_id then
            tx_error = "market.self_buy"
            logs:write("warning", string.format(
                "[services/market/buy.lua] Попытка купить свой лот. buyer_id: %d, lot_id: %d",
                    buyer_id, lot_id))
            error(tx_error)
        end

        if type(seller_id) ~= "number" or seller_id % 1 ~= 0 or seller_id == 0
            or type(resource_id) ~= "number" or resource_id < 0 or resource_id > resource_type_id.gold
            or type(price) ~= "number" or price % 1 ~= 0 or price < 1
            or type(lot_amount) ~= "number" or lot_amount % 1 ~= 0 or lot_amount < 1 then
            tx_error = "market.buy_failed"
            logs:write("error", string.format(
                "[services/market/buy.lua] Некорректные данные лота. buyer_id: %d, lot_id: %d, resource_id: %s, price: %s, amount: %s",
                    buyer_id, lot_id, tostring(resource_id), tostring(price), tostring(lot_amount)))
            error(tx_error)
        end

        if lot_amount < amount then
            tx_error = "market.lot_amount"
            logs:write("warning", string.format(
                "[services/market/buy.lua] В лоте недостаточно товара. buyer_id: %d, lot_id: %d, в лоте: %d, запрошено: %d",
                    buyer_id, lot_id, lot_amount, amount))
            error(tx_error)
        end

        local resource_name = resource_id_type[resource_id]
        local row, row_err = user_get_key(buyer_id, resource_name .. ", limit_resources", true)

        if not row then
            tx_error = row_err or "common.player_not_found"
            logs:write("error", string.format(
                "[services/market/buy.lua] Данные покупателя не найдены. buyer_id: %d, ошибка: %s",
                    buyer_id, tostring(row_err)))
            error(tx_error)
        end

        local have, limit = row[1], row[2]

        if type(have) ~= "number" or have < 0
            or type(limit) ~= "number" or limit < 0 then
            tx_error = "common.execute_failed"
            logs:write("error", string.format(
                "[services/market/buy.lua] Некорректные данные покупателя. buyer_id: %d, %s: %s, limit_resources: %s",
                    buyer_id, resource_name, tostring(have), tostring(limit)))
            error(tx_error)
        end

        if have + amount > limit then
            tx_error = "market.warehouse_full"
            logs:write("warning", string.format(
                "[services/market/buy.lua] Товар не помещается в склад. buyer_id: %d, lot_id: %d, ресурс: %s, есть: %d, покупка: %d, лимит: %d",
                    buyer_id, lot_id, resource_name, have, amount, limit))
            error(tx_error)
        end

        local total = price * amount
        local earned = math.floor(total * 80 / 100)
        local paid, pay_err = user_pay(buyer_id, { money = total }, 1)

        if not paid then
            tx_error = pay_err or "market.buy_failed"
            error(tx_error)
        end

        local res = sqlite:execute("UPDATE market_lots SET amount = amount - ? WHERE id = ?", amount, lot_id)

        if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "market.buy_failed"
            logs:write("error", string.format(
                "[services/market/buy.lua] Не удалось обновить лот. buyer_id: %d, lot_id: %d, код: %s, ошибка: %s",
                    buyer_id, lot_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        remaining = lot_amount - amount

        if remaining == 0 then
            local deleted = sqlite:execute("DELETE FROM market_lots WHERE id = ?", lot_id)

            if deleted ~= sqlite.DONE or sqlite:changes() ~= 1 then
                tx_error = "market.buy_failed"
                logs:write("error", string.format(
                    "[services/market/buy.lua] Не удалось удалить пустой лот. buyer_id: %d, lot_id: %d, код: %s, ошибка: %s",
                        buyer_id, lot_id, tostring(deleted), tostring(sqlite:errmsg())))
                error(tx_error)
            end
        end

        local ok_seller, seller_err = user_set_key(seller_id, user_fields.add[resource_type_id.money], { earned })

        if not ok_seller then
            tx_error = seller_err or "user.update_failed"
            error(tx_error)
        end

        local ok_buyer, buyer_err = user_set_key(buyer_id, user_fields.add[resource_id], { amount })

        if not ok_buyer then
            tx_error = buyer_err or "user.update_failed"
            error(tx_error)
        end

        local buy_key = "market_buy_" .. resource_name

        quest_progress_add(buyer_id, buy_key, amount)
        quest_progress_add(buyer_id, "market_buy_any", amount)
        quest_progress_add(seller_id, "market_sell_" .. resource_name, amount)
        quest_progress_add(seller_id, "market_sell_any", amount)
    end

    local ok, tx_err = transaction("services/market/buy.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/market/buy.lua] Покупка не выполнена. buyer_id: %d, lot_id: %s, amount: %s, ошибка: %s",
                buyer_id, tostring(lot_id), tostring(amount), tostring(tx_error or tx_err)))
        return nil, tx_error or "market.buy_failed"
    end

    logs:write("info", string.format(
        "[services/market/buy.lua] Покупка выполнена. buyer_id: %d, lot_id: %d, ресурс: %s, количество: %d, осталось: %d",
            buyer_id, lot_id, resource_id_type[resource_id] or tostring(resource_id), amount, remaining))

    return remaining
end

return buy