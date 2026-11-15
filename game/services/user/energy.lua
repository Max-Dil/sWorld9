-- game/services/user/energy.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")

local pay = function (user_id, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/user/energy.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 then
        logs:write("warning",
            string.format("[services/user/energy.lua] amount должен быть положительным целым числом. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        return nil, "common.amount_invalid"
    end

    local row, err = user_get_key(user_id, "energy", true)

    if not row then
        logs:write("warning",
            string.format("[services/user/energy.lua] Данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.player_not_found"
    end

    local energy = row[1]

    if type(energy) ~= "number" then
        logs:write("error",
            string.format("[services/user/energy.lua] Некорректное значение энергии. user_id: %d, energy: %s",
                user_id, tostring(energy)))
        return nil, "common.execute_failed"
    end

    if energy < amount then
        logs:write("warning",
            string.format("[services/user/energy.lua] Недостаточно энергии. user_id: %d, energy: %s, требуется: %d",
                user_id, tostring(energy), amount))
        return nil, "common.not_enough_energy"
    end

    local updated, update_err = user_set_key(user_id, "energy = energy - ?", { amount })

    if not updated then
        logs:write("error",
            string.format("[services/user/energy.lua] Ошибка списания энергии. user_id: %d, amount: %d, ошибка: %s",
                user_id, amount, tostring(update_err)))
        return nil, update_err or "common.deduct_failed"
    end

    logs:write("info",
        string.format("[services/user/energy.lua] Энергия списана. user_id: %d, amount: %d, осталось: %s",
            user_id, amount, tostring(energy - amount)))

    return true
end

return pay