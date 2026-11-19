-- main/services/liders/report.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local MAX_PLAYERS = 10000
local INSERT_CHUNK = 500

local ISO_PATTERN = "^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$"

local is_id = function (v)
    return type(v) == "number" and v >= 1 and v % 1 == 0
end

local is_count = function (v)
    return type(v) == "number" and v >= 0 and v % 1 == 0
end

local validate = function (server_id, players)
    if not is_id(server_id) then
        logs:write("warning", string.format(
            "[services/liders/report.lua] Не валидный server_id. тип: %s",
                type(server_id)))
        return "liders.server_id_invalid"
    end

    if type(players) ~= "table" or #players < 1 or #players > MAX_PLAYERS then
        logs:write("warning", string.format(
            "[services/liders/report.lua] Не валидный список игроков. размер: %s",
                tostring(type(players) == "table" and #players or "not_array")))
        return "liders.players_invalid"
    end

    for i = 1, #players do
        local player = players[i]

        if type(player) ~= "table" then
            logs:write("warning", string.format(
                "[services/liders/report.lua] Игрок не является объектом. индекс: %d",
                    i))
            return "liders.player_invalid"
        end

        if not is_id(player.player_id)
            or not is_count(player.value)
            or not is_count(player.captured_territories)
            or type(player.updated_at) ~= "string"
            or #player.updated_at ~= 20
            or not player.updated_at:match(ISO_PATTERN) then
            logs:write("warning", string.format(
                "[services/liders/report.lua] Не валидные данные игрока. индекс: %d, player_id: %s",
                    i, tostring(player.player_id)))
            return "liders.player_invalid"
        end
    end

    return nil
end

local check_server = function (server_id)
    local row, err, state = postgres:query_one(
        "SELECT id FROM servers WHERE id = $1", server_id)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/liders/report.lua] Ошибка запроса сервера. server_id: %d, error: %s, sqlstate: %s",
                    server_id, tostring(err), tostring(state)))
            return "server.get_failed"
        end

        logs:write("warning", string.format(
            "[services/liders/report.lua] Сервер не найден. server_id: %d",
                server_id))
        return "liders.server_not_found"
    end

    return nil
end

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

local report = function (server_id, players)
    local invalid = validate(server_id, players)

    if invalid then
        return nil, invalid
    end

    local server_err = check_server(server_id)

    if server_err then
        return nil, server_err
    end

    local now_utc = os.date("!%Y-%m-%dT%H:%M:%SZ")
    local upserted = 0

    local ok, err = postgres:transaction(function (conn)
        for from = 1, #players, INSERT_CHUNK do
            local to = math.min(from + INSERT_CHUNK - 1, #players)
            upserted = upserted + upsert_chunk(conn, server_id, players, from, to, now_utc)
        end

        return true
    end)

    if not ok then
        logs:write("error", string.format(
            "[services/liders/report.lua] Ошибка сохранения ценностей. server_id: %d, error: %s",
                server_id, tostring(err)))
        return nil, "liders.report_failed"
    end

    logs:write("info", string.format(
        "[services/liders/report.lua] Ценности сохранены. server_id: %d, игроков: %d",
            server_id, upserted))

    return upserted
end

return report