-- main/services/liders/board.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local DEFAULT_LIMIT = 21

local is_id = function (v)
    return type(v) == "number" and v >= 1 and v % 1 == 0
end

local num = function (v)
    return tonumber(v) or 0
end

local resolve_window = function (me, opts)
    local limit = opts.limit or DEFAULT_LIMIT
    local half = math.floor(limit / 2)
    local start = 1

    if opts.offset then
        start = opts.offset
    elseif opts.around_rank then
        start = opts.around_rank - half
    elseif me and me.rank then
        start = me.rank - half
    end

    if start < 1 then
        start = 1
    end

    return start, start + limit - 1, limit
end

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

local board = function (server_id, player_id, opts)
    if not is_id(server_id) then
        logs:write("warning", string.format(
            "[services/liders/board.lua] Не валидный server_id. тип: %s",
                type(server_id)))
        return nil, "liders.server_id_invalid"
    end

    local me = nil

    if is_id(player_id) then
        local me_row, me_err, me_state = select_me(server_id, player_id)

        if not me_row and (me_err or me_state) then
            logs:write("error", string.format(
                "[services/liders/board.lua] Ошибка запроса своей позиции. player_id: %d, error: %s, sqlstate: %s",
                    player_id, tostring(me_err), tostring(me_state)))
            return nil, "liders.board_failed"
        end

        if me_row then
            me = {
                rank = num(me_row.rank),
                value = num(me_row.value),
                captured_territories = num(me_row.captured_territories)
            }
        end
    end

    local start, finish, limit = resolve_window(me, opts or {})
    local rows, err, state = select_window(server_id, start, finish)

    if not rows then
        logs:write("error", string.format(
            "[services/liders/board.lua] Ошибка запроса рейтинга. server_id: %s, error: %s, sqlstate: %s",
                tostring(server_id), tostring(err), tostring(state)))
        return nil, "liders.board_failed"
    end

    local total = 0

    for i = 1, #rows do
        rows[i].rank = num(rows[i].rank)
        rows[i].value = num(rows[i].value)
        rows[i].captured_territories = num(rows[i].captured_territories)

        if i == 1 then
            total = num(rows[i].total)
        end

        rows[i].total = nil
    end

    return {
        total = total,
        me = me,
        players = rows,
        limit = limit,
        offset = start
    }
end

return board