-- game/services/liders/recalc.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local value = require("services.liders.value")
local prices = require("services.liders.prices.constants")
local unit_type_id = require("states.unit.type_id")
local unit_id_type = require("states.unit.id_type")

local select_sql = table.concat({
    "SELECT id, count_cells, captured_territories, money, wood, stone, iron, gold, energy, count_",
    unit_id_type[unit_type_id.unit],
    ", count_",
    unit_id_type[unit_type_id.tank],
    ", count_",
    unit_id_type[unit_type_id.artillery],
    ", count_",
    unit_id_type[unit_type_id.nuclear_artillery],
    " FROM users WHERE is_bot = 0"
})

local select_users = function ()
    local stmt, err = sqlite:prepare(select_sql)

    if not stmt then
        logs:write("error", string.format(
            "[services/liders/recalc.lua] Не удалось подготовить запрос игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "liders.users_query_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    return rows
end

local select_buildings = function ()
    local stmt, err = sqlite:prepare([[
        SELECT user_id, build_type, build_level, COUNT(*) AS n
        FROM cells
        WHERE user_id IS NOT NULL AND user_id != -1 AND build_type IS NOT NULL
        GROUP BY user_id, build_type, build_level
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/liders/recalc.lua] Не удалось подготовить запрос зданий. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "liders.buildings_query_failed"
    end

    local buildings = {}

    for row in stmt:nrows() do
        local user_id = row.user_id
        local levels = type(row.build_type) == "number" and prices.build_values[row.build_type] or nil

        if type(user_id) == "number" and user_id % 1 == 0 and type(levels) == "table" then
            local per = levels[row.build_level]

            if type(per) == "number" and type(row.n) == "number" and row.n > 0 then
                buildings[user_id] = (buildings[user_id] or 0) + per * row.n
            end
        end
    end

    return buildings
end

local update_users = function (rows, buildings)
    local updated = 0
    local players = {}

    local ok, err = transaction("liders_recalc", function ()
        for i = 1, #rows do
            local row = rows[i]
            local user_id = row.id

            if type(user_id) == "number" and user_id % 1 == 0 then
                local territories = type(row.captured_territories) == "number" and row.captured_territories or 0
                local user_value = value(row, buildings[user_id])

                local res = sqlite:execute([[
                    UPDATE users
                    SET value = ?
                    WHERE id = ?
                ]], user_value, user_id)

                if res ~= sqlite.DONE then
                    error(string.format("user_id: %d, ошибка: %s",
                        user_id, tostring(sqlite:errmsg())))
                end

                updated = updated + 1
                players[#players + 1] = {
                    player_id = user_id,
                    value = user_value,
                    captured_territories = territories
                }
            end
        end

        return true
    end)

    if not ok then
        logs:write("error", string.format(
            "[services/liders/recalc.lua] Не удалось пересчитать ценность. ошибка: %s",
                tostring(err)))
        return nil, "liders.recalc_failed"
    end

    return updated, players
end

local recalc = function ()
    local rows, users_err = select_users()

    if not rows then
        return nil, users_err
    end

    local buildings, buildings_err = select_buildings()

    if not buildings then
        return nil, buildings_err
    end

    local updated, players = update_users(rows, buildings)

    if not updated then
        return nil, players
    end

    logs:write("info", string.format(
        "[services/liders/recalc.lua] Ценность пересчитана. игроков: %d",
            updated))

    return updated, players
end

return recalc