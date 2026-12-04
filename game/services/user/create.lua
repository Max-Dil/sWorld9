-- game/services/user/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local hex_color = require("libs.hex_color")
local defaults = require("services.user.defaults")
local user_protection_constants = require("services.user.protection.constants")

local create = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/create.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local color = hex_color()

    local res, err = sqlite:execute([[
        INSERT OR IGNORE INTO users (
            id,
            creation_cost, color,
            capital_X, capital_Y,
            money, limit_money, energy,
            wood, stone, iron, gold, limit_resources,
            military, limit_military,
            count_cells, ideology,
            count_unit, count_tank, count_artillery, count_nuclear_artillery,
            count_build_logger, count_build_quarry, count_build_metallurgical,
            count_build_gold, count_build_bank, count_build_warehouse,
            count_build_housing, count_build_fortress, count_build_barracks,
            count_build_tank, count_build_gunner, count_build_capital,
            protect_until,
            last_active_at
        ) VALUES (
            ?, ?, ?,
            ?, ?, ?, ?, ?,
            ?, ?, ?, ?, ?,
            ?, ?,
            ?, ?,
            ?, ?, ?, ?,
            ?, ?, ?,
            ?, ?, ?,
            ?, ?, ?,
            ?, ?, ?,
            ?,
            ?
        );
    ]],
        user_id,
        defaults.creation_cost, color,
        defaults.capital_X, defaults.capital_Y,
        defaults.money, defaults.limit_money, defaults.energy,
        defaults.wood, defaults.stone, defaults.iron, defaults.gold, defaults.limit_resources,
        defaults.military, defaults.limit_military,
        defaults.count_cells, defaults.ideology,
        defaults.count_unit, defaults.count_tank, defaults.count_artillery, defaults.count_nuclear_artillery,
        defaults.count_build_logger, defaults.count_build_quarry, defaults.count_build_metallurgical,
        defaults.count_build_gold, defaults.count_build_bank, defaults.count_build_warehouse,
        defaults.count_build_housing, defaults.count_build_fortress, defaults.count_build_barracks,
        defaults.count_build_tank, defaults.count_build_gunner, defaults.count_build_capital,
        os.time() + user_protection_constants.duration,
        os.time()
    )

    if not res then
        logs:write("error", string.format(
            "[services/user/create.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/create.lua] Не удалось создать данные. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "user.create_failed"
    end

    local created = sqlite:changes() == 1

    logs:write("info", string.format(
        "[services/user/create.lua] user_id: %d, %s",
            user_id, created and "создан" or "уже существует"))

    return true, created and "created" or "exists"
end

return create