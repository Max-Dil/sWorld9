-- main/services/liders/board/select_me.lua
local postgres = require("db.postgres.postgres")

local select_me = function (server_id, player_id)
    return postgres:query_one([[
        SELECT rank, value, captured_territories
        FROM (
            SELECT ROW_NUMBER() OVER (ORDER BY value DESC, player_id ASC) AS rank,
                   player_id,
                   value,
                   captured_territories
            FROM player_servers
            WHERE server_id = $1
        ) ranked
        WHERE player_id = $2
    ]], server_id, player_id)
end

return select_me