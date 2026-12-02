-- game/services/bots/context/status.lua
local logs = require("luhtp.logs")
local user_get = require("services.user.get")

local status = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/status.lua] Некорректный id бота. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    local user, user_err = user_get(user_id)

    if not user then
        logs:write("error",
            string.format("[services/bots/context/status.lua] Не удалось получить данные игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(user_err)))
        return nil, user_err
    end

    return {
        money = user.money,
        money_cap = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        storage_cap = user.limit_resources,
        military_used = user.military,
        military_cap = user.limit_military,
        cells = user.count_cells,
        captured = user.captured_territories
    }
end

return status