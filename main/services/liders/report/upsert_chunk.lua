-- main/services/liders/report/upsert_chunk.lua
local upsert_chunk = function (conn, server_id, players, from, to, updated_at_default)
    local upserted = 0

    for i = from, to do
        local player = players[i]
        local updated_at = player.updated_at or updated_at_default

        local rows, err, state = conn:query([[
            INSERT INTO player_servers (player_id, server_id, value, captured_territories, updated_at)
            VALUES ($1, $2, $3, $4, $5::timestamptz)
            ON CONFLICT (player_id, server_id) DO UPDATE SET
                value = EXCLUDED.value,
                captured_territories = EXCLUDED.captured_territories,
                updated_at = EXCLUDED.updated_at
        ]], player.player_id, server_id, player.value, player.captured_territories, updated_at)

        if not rows then
            error(string.format("player_id: %s, error: %s, sqlstate: %s",
                tostring(player.player_id), tostring(err), tostring(state)))
        end

        upserted = upserted + 1
    end

    return upserted
end

return upsert_chunk