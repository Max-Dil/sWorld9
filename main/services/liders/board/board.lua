-- main/services/liders/board/board.lua
local logs = require("luhtp.logs")
local constants = require("services.liders.constants")
local is_id = require("services.liders.board.is_id")
local num = require("services.liders.board.num")
local resolve_window = require("services.liders.board.resolve_window")
local select_window = require("services.liders.board.select_window")
local select_me = require("services.liders.board.select_me")

local board = function (server_id, player_id, opts)
    if not is_id(server_id) then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Не валидный server_id. тип: %s",
                type(server_id)))
        return nil, "liders.server_id_invalid"
    end

    if opts ~= nil and type(opts) ~= "table" then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Некорректные параметры окна. тип: %s",
                type(opts)))
        return nil, "liders.board_failed"
    end

    if opts ~= nil and opts.limit ~= nil
        and (not is_id(opts.limit) or opts.limit > constants.MAX_LIMIT) then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Не валидный limit. limit: %s",
                tostring(opts.limit)))
        return nil, "liders.limit_invalid"
    end

    if opts ~= nil and opts.offset ~= nil
        and (not is_id(opts.offset) or opts.offset > constants.MAX_OFFSET) then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Не валидный offset. offset: %s",
                tostring(opts.offset)))
        return nil, "liders.offset_invalid"
    end

    if opts ~= nil and opts.around_rank ~= nil
        and (not is_id(opts.around_rank) or opts.around_rank > constants.MAX_OFFSET) then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Не валидный around_rank. around_rank: %s",
                tostring(opts.around_rank)))
        return nil, "liders.around_rank_invalid"
    end

    if player_id ~= nil and not is_id(player_id) then
        logs:write("warning",
            string.format("[main/services/liders/board/board.lua] Не валидный player_id. player_id: %s, тип: %s",
                tostring(player_id), type(player_id)))
    end

    local me = nil

    if is_id(player_id) then
        local me_row, me_err, me_state = select_me(server_id, player_id)

        if not me_row and (me_err or me_state) then
            logs:write("error",
                string.format("[main/services/liders/board/board.lua] Ошибка запроса своей позиции. player_id: %d, error: %s, sqlstate: %s",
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
        logs:write("error",
            string.format("[main/services/liders/board/board.lua] Ошибка запроса рейтинга. server_id: %s, error: %s, sqlstate: %s",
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