-- game/services/user/reset.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local hex_color = require("libs.hex_color")
local defaults = require("services.user.defaults")
local quest_state_clear = require("services.quests.state.clear")

local release_captures = function (user_id)
    local stmt, err = sqlite:prepare("SELECT x, y FROM cells WHERE invader_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось подготовить запрос захваченных клеток. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    local released = {}

    for row in stmt:nrows() do
        released[#released + 1] = { x = row.x, y = row.y }
    end

    local res, exec_err = sqlite:execute("UPDATE cells SET invader_id = NULL WHERE invader_id = ?", user_id)

    if not res then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось подготовить запрос освобождения клеток. user_id: %d, ошибка: %s",
                user_id, tostring(exec_err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось освободить захваченные клетки. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "user.reset_failed"
    end

    return released
end

local reset = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/reset.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local color = hex_color()

    local released, release_err = release_captures(user_id)

    if not released then
        return nil, release_err
    end

    local res, err = sqlite:execute([[
        UPDATE users SET
            creation_cost             = ?,
            color                     = ?,
            capital_X                 = ?,
            capital_Y                 = ?,
            money                     = ?,
            limit_money               = ?,
            energy                    = ?,
            wood                      = ?,
            stone                     = ?,
            iron                      = ?,
            gold                      = ?,
            limit_resources           = ?,
            military                  = ?,
            limit_military            = ?,
            count_cells               = ?,
            ideology                  = ?,
            count_squads              = ?,
            limit_squads              = ?,
            count_unit                = ?,
            count_tank                = ?,
            count_artillery           = ?,
            count_nuclear_artillery   = ?,
            count_build_logger        = ?,
            count_build_quarry        = ?,
            count_build_metallurgical = ?,
            count_build_gold          = ?,
            count_build_bank          = ?,
            count_build_warehouse     = ?,
            count_build_housing       = ?,
            count_build_fortress      = ?,
            count_build_barracks      = ?,
            count_build_tank          = ?,
            count_build_gunner        = ?,
            count_build_capital       = ?,
            captured_territories      = 0,
            value                     = 0,
            cell_remove_at            = NULL
        WHERE id = ?;
    ]],
        defaults.creation_cost, color,
        defaults.capital_X, defaults.capital_Y,
        defaults.money, defaults.limit_money, defaults.energy,
        defaults.wood, defaults.stone, defaults.iron, defaults.gold, defaults.limit_resources,
        defaults.military, defaults.limit_military,
        defaults.count_cells, defaults.ideology,
        defaults.count_squads, defaults.limit_squads,
        defaults.count_unit, defaults.count_tank, defaults.count_artillery, defaults.count_nuclear_artillery,
        defaults.count_build_logger, defaults.count_build_quarry, defaults.count_build_metallurgical,
        defaults.count_build_gold, defaults.count_build_bank, defaults.count_build_warehouse,
        defaults.count_build_housing, defaults.count_build_fortress, defaults.count_build_barracks,
        defaults.count_build_tank, defaults.count_build_gunner, defaults.count_build_capital,
        user_id
    )

    if not res then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось сбросить данные. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "user.reset_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning", string.format(
            "[services/user/reset.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "user.not_found"
    end

    local quests_cleared, quests_err = quest_state_clear(user_id)

    if not quests_cleared then
        logs:write("error", string.format(
            "[services/user/reset.lua] Не удалось сбросить квесты. user_id: %d, ошибка: %s",
                user_id, tostring(quests_err)))
        return nil, quests_err or "quests.reset_failed"
    end

    logs:write("info", string.format(
        "[services/user/reset.lua] Данные игрока сброшены, освобождено клеток: %d. user_id: %d",
            #released, user_id))

    return true, released
end

return reset