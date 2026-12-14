-- game/services/grid/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/get.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/get.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            cells.x,
            cells.y,
            cells.user_id,
            cells.invader_id,
            cells.army_id,
            cells.wood,
            cells.stone,
            cells.iron,
            cells.gold,
            cells.build_type,
            cells.build_level,
            cells.army_type,
            cells.army_count,
            cells.build_timer,
            cells.unit_timer,
            CASE
                WHEN cities.city_name IS NOT NULL AND owner_clan.id IS NOT NULL THEN
                    owner_clan.name || char(10) || COALESCE(cities.city_name || ' (' || owner.username || ')', cities.city_name)
                ELSE COALESCE(cities.city_name || ' (' || owner.username || ')', cities.city_name)
            END AS city_name,
            owner.color   AS user_color,
            invader.color AS invader_color,
            army.color    AS army_color,
            CASE
                WHEN owner.is_premium = 1
                    AND (owner.premium_until IS NULL OR owner.premium_until > CAST(strftime('%s', 'now') AS INTEGER))
                THEN 1 ELSE 0
            END AS user_premium
        FROM cells
        LEFT JOIN users  owner   ON owner.id   = cells.user_id
        LEFT JOIN users  invader ON invader.id = cells.invader_id
        LEFT JOIN users  army    ON army.id    = cells.army_id
        LEFT JOIN cities         ON cities.x = cells.x AND cities.y = cells.y
        LEFT JOIN clan_members owner_cm ON owner_cm.user_id = cells.user_id AND owner_cm.role != 'ex'
        LEFT JOIN clans owner_clan ON owner_clan.id = owner_cm.clan_id
        LEFT JOIN clan_members invader_cm ON invader_cm.user_id = cells.invader_id AND invader_cm.role != 'ex'
        LEFT JOIN clans invader_clan ON invader_clan.id = invader_cm.clan_id
        LEFT JOIN clan_members army_cm ON army_cm.user_id = cells.army_id AND army_cm.role != 'ex'
        LEFT JOIN clans army_clan ON army_clan.id = army_cm.clan_id
        WHERE cells.x = ? AND cells.y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/get.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_named_values()
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/get.lua] Клетка не найдена. X: %d, Y: %d",
                x, y))
        return nil, "grid.cell_not_found"
    else
        logs:write("error",
            string.format("[services/grid/get.lua] Ошибка выполнения запроса. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return get