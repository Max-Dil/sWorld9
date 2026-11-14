-- game/services/grid/spawn/on_remove.lua
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local distance = config.get_number("SPAWN_DISTANCE") or 6

local on_remove = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/on_remove.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/on_remove.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local res, err = sqlite:execute([[
        DELETE FROM spawn_places
        WHERE x >= ? AND x <= ? AND y >= ? AND y <= ?
            AND (
                NOT EXISTS (
                    SELECT 1 FROM cells
                    WHERE cells.x >= spawn_places.x - ? AND cells.x <= spawn_places.x + ?
                        AND cells.y >= spawn_places.y - ? AND cells.y <= spawn_places.y + ?
                        AND max(abs(cells.x - spawn_places.x), abs(cells.y - spawn_places.y)) = ?
                )
                OR EXISTS (
                    SELECT 1 FROM cells
                    WHERE cells.x >= spawn_places.x - ? + 1 AND cells.x <= spawn_places.x + ? - 1
                        AND cells.y >= spawn_places.y - ? + 1 AND cells.y <= spawn_places.y + ? - 1
                )
            );
    ]], x - distance, x + distance, y - distance, y + distance, distance, distance, distance, distance, distance, distance, distance, distance, distance)

    if not res then
        logs:write("error",
            string.format("[services/grid/spawn/on_remove.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/spawn/on_remove.lua] Ошибка удаления неактуальных мест спавна. X: %d, Y: %d, код: %s, ошибка: %s",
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
            square(x, y, d) AS (
                SELECT a.x0 + a.i, b.y0 + b.i, a.d FROM seq a, seq b
            )
        INSERT OR IGNORE INTO spawn_places (x, y)
        SELECT square.x, square.y
        FROM square
        WHERE NOT EXISTS (
                SELECT 1 FROM cells
                WHERE cells.x = square.x AND cells.y = square.y
            )
            AND NOT EXISTS (
                    SELECT 1 FROM cells
                    WHERE cells.x >= square.x - square.d + 1 AND cells.x <= square.x + square.d - 1
                        AND cells.y >= square.y - square.d + 1 AND cells.y <= square.y + square.d - 1
            )
            AND EXISTS (
                  SELECT 1 FROM cells
                  WHERE cells.x >= square.x - square.d AND cells.x <= square.x + square.d
                      AND cells.y >= square.y - square.d AND cells.y <= square.y + square.d
                      AND max(abs(cells.x - square.x), abs(cells.y - square.y)) = square.d
            );
    ]], x, y, distance)

    if not res then
        logs:write("error",
            string.format("[services/grid/spawn/on_remove.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/spawn/on_remove.lua] Ошибка добавления освободившихся мест спавна. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "grid.spawn_update_failed"
    end

    local added = sqlite:changes()

    logs:write("info",
        string.format("[services/grid/spawn/on_remove.lua] Пересчитаны свободные места спавна после удаления клетки. X: %d, Y: %d, удалено: %d, добавлено: %d",
            x, y, removed, added))

    return true
end

return on_remove