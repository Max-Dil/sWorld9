-- game/services/ai/userdata.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local user_get = require("services.user.get")

local snapshot = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/userdata.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return nil, "ai.userdata_failed"
    end

    local user, err = user_get(user_id)

    if not user or type(user) ~= "table" then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось получить данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "ai.userdata_failed"
    end

    local data = {
        id = user.id,
        username = user.username,
        premium = user.is_premium == 1,
        money = user.money,
        limit_money = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        limit_resources = user.limit_resources,
        cells = user.count_cells,
        captured = user.captured_territories,
        unit = user.count_unit,
        tank = user.count_tank,
        artillery = user.count_artillery,
        nuclear_artillery = user.count_nuclear_artillery,
        builds = {
            capital = user.count_build_capital,
            logger = user.count_build_logger,
            quarry = user.count_build_quarry,
            metallurgical = user.count_build_metallurgical,
            gold = user.count_build_gold,
            bank = user.count_build_bank,
            warehouse = user.count_build_warehouse,
            housing = user.count_build_housing,
            fortress = user.count_build_fortress,
            barracks = user.count_build_barracks,
            tank = user.count_build_tank,
            gunner = user.count_build_gunner
        },
        value = user.value
    }

    local ok, encoded = pcall(cjson.encode, data)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось закодировать данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(encoded)))
        return nil, "ai.userdata_failed"
    end

    return encoded
end

local exports = {}

exports.snapshot = snapshot

return exports