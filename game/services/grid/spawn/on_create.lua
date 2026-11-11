-- game/services/grid/spawn/on_create.lua
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local distance = config.get_number("SPAWN_DISTANCE") or 6
 
local on_create = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/on_create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/on_create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local res, err = sqlite:execute([[
        DELETE FROM spawn_places
        WHERE x >= ? AND x <= ? AND y >= ? AND y <= ?;
    ]], x - distance + 1, x + distance - 1, y - distance + 1, y + distance - 1)

    if not res then
        logs:write("error",
            string.format("[services/grid/spawn/on_create.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/spawn/on_create.lua] Ошибка удаления мест спавна рядом с новой клеткой. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "grid.spawn_update_failed"
    end

    local removed = sqlite:changes()

    res, err = sqlite:execute([[
        WITH RECURSIVE
            params(x0, y0, d) AS (
                VALUES (?, ?, ?)
            ),
            seq(i, x0, y0, d) AS (
                SELECT -d, x0, y0, d FROM params
                UNION ALL
                SELECT i + 1, x0, y0, d FROM seq WHERE i < d
            ),
            ring(x, y, d) AS (
                SELECT x0 + i, y0 - d, d FROM seq
                UNION ALL
                SELECT x0 + i, y0 + d, d FROM seq
                UNION ALL
                SELECT x0 - d, y0 + i, d FROM seq WHERE i > -d AND i < d
                UNION ALL
                SELECT x0 + d, y0 + i, d FROM seq WHERE i > -d AND i < d
            )
        INSERT OR IGNORE INTO spawn_places (x, y)
        SELECT ring.x, ring.y
        FROM ring
        WHERE NOT EXISTS (
                SELECT 1 FROM cells
                WHERE cells.x = ring.x AND cells.y = ring.y
            )
            AND NOT EXISTS (
                SELECT 1 FROM cells
                WHERE cells.x >= ring.x - ring.d + 1 AND cells.x <= ring.x + ring.d - 1
                    AND cells.y >= ring.y - ring.d + 1 AND cells.y <= ring.y + ring.d - 1
            );
    ]], x, y, distance)

    if not res then
        logs:write("error",
            string.format("[services/grid/spawn/on_create.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/spawn/on_create.lua] Ошибка добавления свободных мест спавна вокруг новой клетки. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "grid.spawn_update_failed"
    end

    local added = sqlite:changes()

    logs:write("info",
        string.format("[services/grid/spawn/on_create.lua] Пересчитаны свободные места спавна после создания клетки. X: %d, Y: %d, удалено: %d, добавлено: %d",
            x, y, removed, added))

    return true
end

return on_create