-- game/services/vassals/tax.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local MAX_TAX = 20

local VASSAL_CHECK = [[
    SELECT 1
    FROM cells
    WHERE invader_id = ?
        AND user_id = ?
    LIMIT 1
]]

local UPSERT_QUERY = [[
    INSERT INTO vassal_taxes (lord_id, vassal_id, tax)
    VALUES (?, ?, ?)
    ON CONFLICT (lord_id, vassal_id) DO UPDATE SET tax = excluded.tax
]]

local is_vassal = function (lord_id, vassal_id)
    local stmt, err = sqlite:prepare(VASSAL_CHECK)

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
    if type(lord_id) ~= "number" or lord_id % 1 ~= 0 or lord_id < 1 then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Некорректный id лорда. lord_id: %s",
                tostring(lord_id)))
        return nil, "user.id_invalid"
    end

    if type(vassal_id) ~= "number" or vassal_id % 1 ~= 0 or vassal_id < 1 then
        logs:write("warning", string.format(
            "[services/vassals/tax.lua] Некорректный id вассала. lord_id: %d, vassal_id: %s",
                lord_id, tostring(vassal_id)))
        return nil, "vassals.player_invalid"
    end

    if type(tax_value) ~= "number" or tax_value % 1 ~= 0 or tax_value < 0 or tax_value > MAX_TAX then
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

    local res, err = sqlite:execute(UPSERT_QUERY, lord_id, vassal_id, tax_value)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/vassals/tax.lua] Не удалось сохранить налог. lord_id: %d, vassal_id: %d, tax: %d, код: %s, ошибка: %s",
                lord_id, vassal_id, tax_value, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "vassals.tax_failed"
    end

    logs:write("info", string.format(
        "[services/vassals/tax.lua] Налог вассала сохранён. lord_id: %d, vassal_id: %d, tax: %d",
            lord_id, vassal_id, tax_value))

    return true
end

return tax