-- game/services/grid/chunk.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local chunk = function (min_x, max_x, min_y, max_y)
    if type(min_x) ~= "number" or min_x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] min_x должен быть целым числом. min_x: %s, тип: %s",
                tostring(min_x), type(min_x)))
        return nil, "grid.min_x_invalid"
    end
    if type(max_x) ~= "number" or max_x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] max_x должен быть целым числом. max_x: %s, тип: %s",
                tostring(max_x), type(max_x)))
        return nil, "grid.max_x_invalid"
    end
    if type(min_y) ~= "number" or min_y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] min_y должен быть целым числом. min_y: %s, тип: %s",
                tostring(min_y), type(min_y)))
        return nil, "grid.min_y_invalid"
    end
    if type(max_y) ~= "number" or max_y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] max_y должен быть целым числом. max_y: %s, тип: %s",
                tostring(max_y), type(max_y)))
        return nil, "grid.max_y_invalid"
    end
    if min_x > max_x then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] min_x больше max_x. min_x: %s, max_x: %s",
                tostring(min_x), tostring(max_x)))
        return nil, "grid.min_max_x_invalid"
    end
    if min_y > max_y then
        logs:write("warning",
            string.format("[services/grid/chunk.lua] min_y больше max_y. min_y: %s, max_y: %s",
                tostring(min_y), tostring(max_y)))
        return nil, "grid.min_max_y_invalid"
    end

    local query = [[
        SELECT
            c.x,
            c.y,
            c.user_id,
            c.invader_id,
            c.army_id,
            c.wood,
            c.stone,
            c.iron,
            c.gold,
            c.build_type,
            c.build_level,
            c.army_type,
            c.army_count,
            c.build_timer,
            c.unit_timer,
            owner.color AS user_color,
            invader.color AS invader_color,
            army.color AS army_color,
            CASE
                WHEN owner.is_premium = 1
                    AND (owner.premium_until IS NULL OR owner.premium_until > CAST(strftime('%s', 'now') AS INTEGER))
                THEN 1 ELSE 0
            END AS user_premium,
            CASE
                WHEN cities.city_name IS NOT NULL AND owner_clan.id IS NOT NULL THEN
                    owner_clan.name || char(10) || COALESCE(cities.city_name || ' (' || owner.username || ')', cities.city_name)
                ELSE COALESCE(cities.city_name || ' (' || owner.username || ')', cities.city_name)
            END AS city_name
        FROM cells c
        LEFT JOIN users owner ON owner.id = c.user_id
        LEFT JOIN users invader ON invader.id = c.invader_id
        LEFT JOIN users army ON army.id = c.army_id
        LEFT JOIN cities ON cities.x = c.x AND cities.y = c.y
        LEFT JOIN clan_members owner_cm ON owner_cm.user_id = c.user_id AND owner_cm.role != 'ex'
        LEFT JOIN clans owner_clan ON owner_clan.id = owner_cm.clan_id
        LEFT JOIN clan_members invader_cm ON invader_cm.user_id = c.invader_id AND invader_cm.role != 'ex'
        LEFT JOIN clans invader_clan ON invader_clan.id = invader_cm.clan_id
        LEFT JOIN clan_members army_cm ON army_cm.user_id = c.army_id AND army_cm.role != 'ex'
        LEFT JOIN clans army_clan ON army_clan.id = army_cm.clan_id
        WHERE c.x >= ? AND c.x <= ? AND c.y >= ? AND c.y <= ?
        ORDER BY c.y, c.x;
    ]]

    local stmt, err = sqlite:prepare(query)

    if not stmt then
        logs:write("error",
            string.format("[services/grid/chunk.lua] Ошибка подготовки запроса к бд: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(min_x, max_x, min_y, max_y)

    local result = {}

    for row in stmt:nrows() do
        result[#result + 1] = row
    end

    return result
end

return chunk