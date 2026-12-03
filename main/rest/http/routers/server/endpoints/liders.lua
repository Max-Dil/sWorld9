-- main/rest/http/routers/server/endpoints/liders.lua
local liders_board = require("services.liders.board.board")
local liders_constants = require("services.liders.constants")
local parse_id = require("libs.parse_id")
local logs = require("luhtp.logs")

local liders = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/liders.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local server_id = parse_id(req.query.server_id)

    if not server_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/liders.lua] Не валидный server_id. значение: %s, Host: %s",
                tostring(req.query.server_id), host))
        return res:status(400):json({code = "liders.server_id_invalid"})
    end

    local opts = {}

    local offset = parse_id(req.query.offset)

    if offset then
        if offset > liders_constants.MAX_OFFSET then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/liders.lua] Слишком большой offset. offset: %d, Host: %s",
                    offset, host))
            return res:status(400):json({code = "liders.offset_invalid"})
        end
        opts.offset = offset
    end

    local around_rank = parse_id(req.query.around_rank)

    if around_rank then
        if around_rank > liders_constants.MAX_OFFSET then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/liders.lua] Слишком большой around_rank. around_rank: %d, Host: %s",
                    around_rank, host))
            return res:status(400):json({code = "liders.around_rank_invalid"})
        end
        opts.around_rank = around_rank
    end

    local limit = parse_id(req.query.limit)

    if limit then
        if limit > liders_constants.MAX_LIMIT then
            logs:write("warning",
                string.format("[main/rest/http/routers/server/endpoints/liders.lua] Слишком большой limit. limit: %d, Host: %s",
                    limit, host))
            return res:status(400):json({code = "liders.limit_invalid"})
        end
        opts.limit = limit
    elseif not opts.offset then
        opts.limit = liders_constants.DEFAULT_LIMIT
    end

    local data, err = liders_board(server_id, user_id, opts)

    if not data then
        logs:write("warning",
            string.format("[main/rest/http/routers/server/endpoints/liders.lua] Не удалось получить рейтинг. server_id: %d, user_id: %d, код: %s, Host: %s",
                server_id, user_id, tostring(err), host))
        return res:status(500):json({code = err or "liders.board_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/server/endpoints/liders.lua] Рейтинг отдан. server_id: %d, user_id: %d, Host: %s",
            server_id, user_id, host))

    return res:status(200):json(data)
end

return liders