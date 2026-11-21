-- game/services/market/cancel.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local resource_type_id = require("states.resource.type_id")
local resource_id_type = require("states.resource.id_type")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_fields = require("services.user.fields")
local transaction = require("services.transaction")

local ENERGY_COST = 1
local CANCEL_RATE = 80

local SELECT_LOT = [[
    SELECT seller_id, resource_id, price, amount
    FROM market_lots
    WHERE id = ?
]]

local DELETE_LOT = "DELETE FROM market_lots WHERE id = ?"

local cancel = function (user_id, lot_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/market/cancel.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(lot_id) ~= "number" or lot_id % 1 ~= 0 or lot_id < 1 then
        logs:write("warning", string.format(
            "[services/market/cancel.lua] Некорректный id лота. user_id: %d, lot_id: %s",
                user_id, tostring(lot_id)))
        return nil, "market.lot_invalid"
    end

    local refund, resource_name, tx_error
    local tx_callback = function ()
        local stmt = sqlite:prepare(SELECT_LOT)

        if not stmt then
            tx_error = "market.cancel_failed"
            logs:write("error", string.format(
                "[services/market/cancel.lua] Не удалось подготовить запрос лота. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(lot_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "market.lot_not_found"
            logs:write("warning", string.format(
                "[services/market/cancel.lua] Лот не найден. user_id: %d, lot_id: %d",
                    user_id, lot_id))
            error(tx_error)
        end

        local seller_id, resource_id = stmt:get_value(0), stmt:get_value(1)
        local amount = stmt:get_value(3)

        if seller_id ~= user_id then
            tx_error = "market.cancel_not_own"
            logs:write("warning", string.format(
                "[services/market/cancel.lua] Лот принадлежит другому игроку. user_id: %d, lot_id: %d, продавец: %s",
                    user_id, lot_id, tostring(seller_id)))
            error(tx_error)
        end

        if type(resource_id) ~= "number" or resource_id < 0 or resource_id > resource_type_id.gold
            or type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
            tx_error = "market.cancel_failed"
            logs:write("error", string.format(
                "[services/market/cancel.lua] Некорректные данные лота. user_id: %d, lot_id: %d, resource_id: %s, amount: %s",
                    user_id, lot_id, tostring(resource_id), tostring(amount)))
            error(tx_error)
        end

        resource_name = resource_id_type[resource_id]
        refund = math.floor(amount * CANCEL_RATE / 100)

        if refund < 1 then
            refund = 1
        end

        local row, row_err = user_get_key(user_id, resource_name .. ", limit_resources", true)

        if not row then
            tx_error = row_err or "common.player_not_found"
            logs:write("error", string.format(
                "[services/market/cancel.lua] Данные игрока не найдены. user_id: %d, ошибка: %s",
                    user_id, tostring(row_err)))
            error(tx_error)
        end

        local have, limit = row[1], row[2]

        if type(have) ~= "number" or have < 0
            or type(limit) ~= "number" or limit < 0 then
            tx_error = "common.execute_failed"
            logs:write("error", string.format(
                "[services/market/cancel.lua] Некорректные данные игрока. user_id: %d, %s: %s, limit_resources: %s",
                    user_id, resource_name, tostring(have), tostring(limit)))
            error(tx_error)
        end

        if have + refund > limit then
            tx_error = "market.warehouse_full"
            logs:write("warning", string.format(
                "[services/market/cancel.lua] Ресурсы лота не помещаются в склад. user_id: %d, lot_id: %d, ресурс: %s, есть: %d, возврат: %d, лимит: %d",
                    user_id, lot_id, resource_name, have, refund, limit))
            error(tx_error)
        end

        local paid, pay_err = user_pay(user_id, nil, ENERGY_COST)

        if not paid then
            tx_error = pay_err or "market.cancel_failed"
            error(tx_error)
        end

        local res = sqlite:execute(DELETE_LOT, lot_id)

        if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "market.cancel_failed"
            logs:write("error", string.format(
                "[services/market/cancel.lua] Не удалось удалить лот. user_id: %d, lot_id: %d, код: %s, ошибка: %s",
                    user_id, lot_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local ok_add, add_err = user_set_key(user_id, user_fields.add[resource_id], { refund })

        if not ok_add then
            tx_error = add_err or "user.update_failed"
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/market/cancel.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/market/cancel.lua] Отмена лота не выполнена. user_id: %d, lot_id: %s, ошибка: %s",
                user_id, tostring(lot_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "market.cancel_failed"
    end

    logs:write("info", string.format(
        "[services/market/cancel.lua] Лот отменён. user_id: %d, lot_id: %d, ресурс: %s, возврат: %d",
            user_id, lot_id, tostring(resource_name), refund))

    return {
        id = lot_id,
        refund = refund
    }
end

return cancel