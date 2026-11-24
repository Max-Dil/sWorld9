-- game/rest/ws/handlers/messages/vassals/tax.lua
local logs = require("luhtp.logs")
local vassal_tax = require("services.vassals.tax")

local MAX_TAX = 20

local tax = function (result, data, ws)
    local user_id = ws.user_id
    local vassal_id = data.vassal_id
    local tax_value = data.tax

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/vassals/tax.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    if type(vassal_id) ~= "number" or vassal_id % 1 ~= 0 or vassal_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/vassals/tax.lua] Некорректный id вассала. user_id: %d, vassal_id: %s",
                user_id, tostring(vassal_id)))
        result.error = "vassals.player_invalid"
        return
    end

    if vassal_id == user_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/vassals/tax.lua] Попытка установить налог себе. user_id: %d",
                user_id))
        result.error = "vassals.self_tax"
        return
    end

    if type(tax_value) ~= "number" or tax_value % 1 ~= 0 or tax_value < 0 or tax_value > MAX_TAX then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/vassals/tax.lua] Некорректный налог. user_id: %d, vassal_id: %d, tax: %s",
                user_id, vassal_id, tostring(tax_value)))
        result.error = "vassals.tax_invalid"
        return
    end

    local ok, err = vassal_tax(user_id, vassal_id, tax_value)

    if not ok then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/vassals/tax.lua] Ошибка установки налога. user_id: %d, vassal_id: %d, tax: %d, код: %s",
                user_id, vassal_id, tax_value, tostring(err)))
        result.error = err or "vassals.tax_failed"
        return
    end

    result.data = {
        vassal_id = vassal_id,
        tax = tax_value
    } -- TODO: экономия gc, проверить какие данные реально нужны клиенту

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/vassals/tax.lua] Налог вассала изменён. user_id: %d, vassal_id: %d, tax: %d",
            user_id, vassal_id, tax_value))
end

return tax