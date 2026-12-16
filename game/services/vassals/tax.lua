-- game/services/vassals/tax.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local tax_energy_cost = 1

local current_tax = function (lord_id, vassal_id)
    local stmt, err = sqlite:prepare("SELECT tax FROM vassal_taxes WHERE lord_id = ? AND vassal_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/vassals/tax.lua] Не удалось подготовить запрос текущего налога. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, tostring(err or sqlite:errmsg())))
        return nil, "vassals.tax_failed"
    end

    stmt:bind_values(lord_id, vassal_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil
    else
        logs:write("error", string.format(
            "[services/vassals/tax.lua] Ошибка чтения текущего налога. lord_id: %d, vassal_id: %d, код: %s, ошибка: %s",
                lord_id, vassal_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "vassals.tax_failed"
    end
end

local is_vassal = function (lord_id, vassal_id)
    local stmt, err = sqlite:prepare([[
        SELECT 1
        FROM cells
        WHERE invader_id = ?
            AND user_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/vassals/tax.lua] Не удалось подготовить запрос проверки вассала. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, tostring(err or sqlite:errmsg())))
        return nil, "vassals.tax_failed"
    end

    stmt:bind_values(lord_id, vassal_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[services/vassals/tax.lua] Ошибка проверки вассала. lord_id: %d, vassal_id: %d, код: %s, ошибка: %s",
                lord_id, vassal_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "vassals.tax_failed"
    end
end

local tax = function (lord_id, vassal_id, tax_value)
    if type(lord_id) ~= "number" or lord_id % 1 ~= 0 or lord_id == 0 then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Некорректный id лорда. lord_id: %s",
                tostring(lord_id)))
        return nil, "user.id_invalid"
    end

    if type(vassal_id) ~= "number" or vassal_id % 1 ~= 0 or vassal_id == 0 then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Некорректный id вассала. lord_id: %d, vassal_id: %s",
                lord_id, tostring(vassal_id)))
        return nil, "vassals.player_invalid"
    end

    if type(tax_value) ~= "number" or tax_value % 1 ~= 0 or tax_value < 0 or tax_value > 20 then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Некорректный налог. lord_id: %d, vassal_id: %d, tax: %s",
                lord_id, vassal_id, tostring(tax_value)))
        return nil, "vassals.tax_invalid"
    end

    local found, check_err = is_vassal(lord_id, vassal_id)

    if found == nil then
        return nil, check_err
    end

    if not found then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Игрок не является вассалом лорда. lord_id: %d, vassal_id: %d",
                lord_id, vassal_id))
        return nil, "vassals.not_vassal"
    end

    local existing, existing_err = current_tax(lord_id, vassal_id)

    if existing == nil and existing_err then
        return nil, existing_err
    end

    if existing == tax_value then
        logs:write("info", string.format(
            "[services/vassals/tax.lua] Налог вассала не изменился. lord_id: %d, vassal_id: %d, tax: %d",
                lord_id, vassal_id, tax_value))
        return true
    end

    local tx_error

    local ok, err = transaction("services/vassals/tax.lua", function ()
        local ok_pay, pay_err = user_pay(lord_id, nil, tax_energy_cost)

        if not ok_pay then
            tx_error = pay_err or "common.not_enough_energy"
            logs:write("warning", string.format(
                "[services/vassals/tax.lua] Оплата смены налога не выполнена. lord_id: %d, vassal_id: %d, ошибка: %s",
                    lord_id, vassal_id, tostring(pay_err)))
            error(tx_error)
        end

        local res, upsert_err = sqlite:execute([[
            INSERT INTO vassal_taxes (lord_id, vassal_id, tax)
            VALUES (?, ?, ?)
            ON CONFLICT (lord_id, vassal_id) DO UPDATE SET tax = excluded.tax
        ]], lord_id, vassal_id, tax_value)

        if res ~= sqlite.DONE then
            tx_error = "vassals.tax_failed"
            logs:write("error", string.format(
                "[services/vassals/tax.lua] Не удалось сохранить налог. lord_id: %d, vassal_id: %d, tax: %d, код: %s, ошибка: %s",
                    lord_id, vassal_id, tax_value, tostring(res), tostring(upsert_err or sqlite:errmsg())))
            error(tx_error)
        end
    end)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Смена налога не выполнена. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, message))
        return nil, message
    end

    messages.send(lord_id, ws_constants.user_get_data)

    logs:write("info", string.format(
        "[services/vassals/tax.lua] Налог вассала сохранён. lord_id: %d, vassal_id: %d, tax: %d, энергия: %d",
            lord_id, vassal_id, tax_value, tax_energy_cost))

    return true
end

return tax