-- game/services/user/reset.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local hex_color = require("libs.hex_color")

local reset = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/data/reset.lua] user_id не является целым числом. user_id: %s, тип: %s",
            tostring(user_id), type(user_id)))
        return nil, "user_id не является целым числом"
    end

    local res = sqlite:execute("DELETE FROM user_data WHERE id = ?", user_id)
    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/data/reset.lua] Не удалось удалить старые данные. user_id: %d, код: %s",
            user_id, tostring(res)))
        return nil, "Не удалось удалить старые данные"
    end

    local color = hex_color()

    res = sqlite:execute([[
        INSERT INTO user_data (
            id,
            creation_cost,
            color,
            capital_X,
            capital_Y,
            money,
            limit_money,
            energy,
            wood,
            stone,
            iron,
            gold,
            limit_resources,
            military,
            limit_military,
            count_cells,
            ideology,
            count_unit,
            count_tank,
            count_artillery,
            count_nuclear_artillery,
            count_build_logger,
            count_build_quarry,
            count_build_metallurgical,
            count_build_gold,
            count_build_bank,
            count_build_warehouse,
            count_build_housing,
            count_build_fortress,
            count_build_barracks,
            count_build_tank,
            count_build_gunner
        ) VALUES (
            ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
            ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
            ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
            ?, ?
        );
    ]],
        user_id,      -- id
        1.0,          -- creation_cost
        color,        -- color
        nil,          -- capital_X
        nil,          -- capital_Y
        100,          -- money
        100,          -- limit_money
        3,            -- energy
        0,            -- wood
        0,            -- stone
        0,            -- iron
        0,            -- gold
        100,          -- limit_resources
        0,            -- military
        0,            -- limit_military
        0,            -- count_cells
        1,            -- ideology
        0,            -- count_unit
        0,            -- count_tank
        0,            -- count_artillery
        0,            -- count_nuclear_artillery
        0,            -- count_build_logger
        0,            -- count_build_quarry
        0,            -- count_build_metallurgical
        0,            -- count_build_gold
        0,            -- count_build_bank
        0,            -- count_build_warehouse
        0,            -- count_build_housing
        0,            -- count_build_fortress
        0,            -- count_build_barracks
        0,            -- count_build_tank
        0             -- count_build_gunner
    )

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/data/reset.lua] Не удалось создать новые данные. user_id: %d, код: %s, ошибка: %s",
            user_id, tostring(res), sqlite:errmsg()))
        return nil, "Не удалось создать новые данные"
    end

    logs:write("info", string.format(
        "[services/user/data/reset.lua] Данные игрока сброшены. user_id: %d",
        user_id))

    return true
end

return reset