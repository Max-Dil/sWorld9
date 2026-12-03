-- main/services/liders/board/resolve_window.lua
local constants = require("services.liders.constants")

local resolve_window = function (me, opts)
    local limit = opts.limit or constants.DEFAULT_LIMIT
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

return resolve_window