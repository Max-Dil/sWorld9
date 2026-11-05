-- main/services/user/list.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local DEFAULT_LIMIT = 50
local MAX_LIMIT = 100

local list = function (page, limit)
    page = tonumber(page)
    limit = tonumber(limit)

    if not page or page < 1 then
        page = 1
    end

    if not limit or limit < 1 then
        limit = DEFAULT_LIMIT
    elseif limit > MAX_LIMIT then
        limit = MAX_LIMIT
    end

    local offset = (page - 1) * limit

    local total_row, err, state = postgres:query_one("SELECT COUNT(*) AS total FROM users")
    if not total_row then
        logs:write("error", string.format(
            "[services/user/list.lua] Ошибка подсчёта пользователей. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "Не удалось получить список пользователей"
    end

    local rows, rerr, rstate = postgres:query([[
        SELECT id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
        FROM users
        ORDER BY id ASC
        LIMIT $1 OFFSET $2
    ]], limit, offset)

    if not rows then
        logs:write("error", string.format(
            "[services/user/list.lua] Ошибка запроса списка пользователей. error: %s, sqlstate: %s",
                tostring(rerr), tostring(rstate)))
        return nil, "Не удалось получить список пользователей"
    end

    logs:write("info", string.format(
        "[services/user/list.lua] Список пользователей получен. page: %d, limit: %d, количество: %d",
            page, limit, #rows))

    return {
        users = rows,
        total = tonumber(total_row.total) or 0,
        page = page,
        limit = limit
    }
end

return list
