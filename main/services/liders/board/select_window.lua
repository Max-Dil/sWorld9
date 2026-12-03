-- main/services/liders/board/select_window.lua
local postgres = require("db.postgres.postgres")

local select_window = function (server_id, start, finish)
    return postgres:query([[
        SELECT rank, player_id, username, value, captured_territories, total
        FROM (
            SELECT ROW_NUMBER() OVER (ORDER BY ps.value DESC, ps.player_id ASC) AS rank,
                   ps.player_id AS player_id,
                   u.username AS username,
                   ps.value AS value,
                   ps.captured_territories AS captured_territories,
                   COUNT(*) OVER () AS total
            FROM player_servers ps
            INNER JOIN users u ON u.id = ps.player_id
            WHERE ps.server_id = $1
        ) ranked
        WHERE rank >= $2 AND rank <= $3
        ORDER BY rank ASC
    ]], server_id, start, finish)
end

return select_window