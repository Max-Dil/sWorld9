-- game/services/market/create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local resource_type_id = require("states.resource.type_id")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_fields = require("services.user.fields")
local transaction = require("services.transaction")

local create = function (user_id, resource, amount, price)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/market/create.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local resource_id = resource_type_id[type(resource) == "string" and resource or ""]

    if resource_id == nil or resource_id > resource_type_id.gold then
        logs:write("warning", string.format(
            "[services/market/create.lua] Неизвестный ресурс. user_id: %d, ресурс: %s",
                user_id, tostring(resource)))
        return nil, "market.resource_invalid"
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[services/market/create.lua] Некорректное количество товара. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        return nil, "market.amount_invalid"
    end

    if type(price) ~= "number" or price % 1 ~= 0 or price < 1 or price > 1000000 then
        logs:write("warning", string.format(
            "[services/market/create.lua] Некорректная цена товара. user_id: %d, price: %s",
                user_id, tostring(price)))
        return nil, "market.price_invalid"
    end

    local row, err = user_get_key(user_id, resource .. ", limit_money", true)

    if not row then
        logs:write("error", string.format(
            "[services/market/create.lua] Данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.player_not_found"
    end

    local have, money_limit = row[1], row[2]

    if type(have) ~= "number" or have < 0
        or type(money_limit) ~= "number" or money_limit < 0 then
        logs:write("error", string.format(
            "[services/market/create.lua] Некорректные данные игрока. user_id: %d, %s: %s, limit_money: %s",
                user_id, resource, tostring(have), tostring(money_limit)))
        return nil, "common.execute_failed"
    end

    if have < amount then
        logs:write("warning", string.format(
            "[services/market/create.lua] Недостаточно ресурсов для выставления. user_id: %d, ресурс: %s, есть: %d, требуется: %d",
                user_id, resource, have, amount))
        return nil, "common.not_enough_resources"
    end

    if amount * price > money_limit then
        logs:write("warning", string.format(
            "[services/market/create.lua] Сумма лота превышает лимит монет. user_id: %d, amount: %d, price: %d, лимит: %d",
                user_id, amount, price, money_limit))
        return nil, "market.lot_too_expensive"
    end

    local lot_id, lot_amount, tx_error
    local tx_callback = function ()
        local ok_sub, sub_err = user_set_key(user_id, user_fields.sub[resource_id], { amount })

        if not ok_sub then
            tx_error = sub_err or "user.update_failed"
            error(tx_error)
        end

        local res = sqlite:execute([[
            INSERT INTO market_lots (seller_id, resource_id, price, amount, created_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (seller_id, resource_id, price) DO UPDATE SET amount = amount + excluded.amount
        ]], user_id, resource_id, price, amount, os.time())

        if res ~= sqlite.DONE then
            tx_error = "market.create_failed"
            logs:write("error", string.format(
                "[services/market/create.lua] Не удалось сохранить лот. user_id: %d, код: %s, ошибка: %s",
                    user_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local stmt = sqlite:prepare([[
            SELECT id, amount
            FROM market_lots
            WHERE seller_id = ? AND resource_id = ? AND price = ?
        ]])

        if not stmt then
            tx_error = "market.create_failed"
            logs:write("error", string.format(
                "[services/market/create.lua] Не удалось прочитать лот. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(user_id, resource_id, price)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "market.create_failed"
            logs:write("error", string.format(
                "[services/market/create.lua] Лот не найден после сохранения. user_id: %d",
                    user_id))
            error(tx_error)
        end

        local values = stmt:get_values()
        lot_id, lot_amount = values[1], values[2]

        if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1
            or type(lot_amount) ~= "number" or lot_amount % 1 ~= 0 or lot_amount < 1 then
            tx_error = "market.create_failed"
            logs:write("error", string.format(
                "[services/market/create.lua] Некорректные данные лота после сохранения. user_id: %d",
                    user_id))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/market/create.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/market/create.lua] Выставление товара не выполнено. user_id: %d, ресурс: %s, amount: %d, price: %d, ошибка: %s",
                user_id, resource, amount, price, tostring(tx_error or tx_err)))
        return nil, tx_error or "market.create_failed"
    end

    logs:write("info", string.format(
        "[services/market/create.lua] Товар выставлен. user_id: %d, лот: %d, ресурс: %s, amount: %d, price: %d",
            user_id, lot_id, resource, amount, price))

    return {
        id = lot_id,
        amount = lot_amount
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return create