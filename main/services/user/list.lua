-- main/services/user/list.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local DEFAULT_LIMIT = 50
local MAX_LIMIT = 100

local list = function (page, limit, search, sort_by, sort_order, is_admin, is_premium)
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

    local where_clauses = {}
    local params = {}
    local param_idx = 1

    if search and type(search) == "string" and search ~= "" then
        table.insert(where_clauses, string.format("username ILIKE $%d", param_idx))
        table.insert(params, "%" .. search .. "%")
        param_idx = param_idx + 1
    end

    if is_admin == "true" then
        table.insert(where_clauses, "is_admin = TRUE")
    elseif is_admin == "false" then
        table.insert(where_clauses, "is_admin = FALSE")
    end

    if is_premium == "true" then
        table.insert(where_clauses, "is_premium = TRUE")
    elseif is_premium == "false" then
        table.insert(where_clauses, "is_premium = FALSE")
    end

    local where_sql = ""
    if #where_clauses > 0 then
        where_sql = "WHERE " .. table.concat(where_clauses, " AND ")
    end

    local count_sql = "SELECT COUNT(*) AS total FROM users " .. where_sql
    local total_row, err, state

    if #params > 0 then
        total_row, err, state = postgres:query_one(count_sql, unpack(params))
    else
        total_row, err, state = postgres:query_one(count_sql)
    end

    if not total_row then
        logs:write("error", string.format(
            "[services/user/list.lua] Ошибка подсчёта пользователей. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "Не удалось получить список пользователей"
    end

    local allowed_sort_columns = {
        id = "id",
        username = "username",
        created_at = "created_at"
    }

    local order_col = allowed_sort_columns[sort_by] or "id"
    local order_dir = (sort_order == "desc") and "DESC" or "ASC"

    table.insert(params, limit)
    local limit_idx = param_idx
    param_idx = param_idx + 1

    table.insert(params, offset)
    local offset_idx = param_idx

    local data_sql = string.format([[
        SELECT id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
        FROM users
        %s
        ORDER BY %s %s
        LIMIT $%d OFFSET $%d
    ]], where_sql, order_col, order_dir, limit_idx, offset_idx)

    local rows, rerr, rstate = postgres:query(data_sql, unpack(params))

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