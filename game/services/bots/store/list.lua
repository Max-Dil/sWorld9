-- game/services/bots/store/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local list = function (page, limit, query)
    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning",
            string.format("[services/bots/store/list.lua] Некорректная страница списка ботов. Page: %s, Тип: %s",
                tostring(page), type(page)))
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > store_constants.max_limit) then
        logs:write("warning",
            string.format("[services/bots/store/list.lua] Некорректный лимит списка ботов. Limit: %s, Тип: %s",
                tostring(limit), type(limit)))
        return nil, "admin.limit_invalid"
    end

    if query ~= nil and (type(query) ~= "string" or #query > store_constants.max_query_length) then
        logs:write("warning",
            string.format("[services/bots/store/list.lua] Некорректный поисковый запрос ботов. Query: %s, Тип: %s",
                tostring(query), type(query)))
        return nil, "admin.query_invalid"
    end

    page = page or store_constants.default_page
    limit = limit or store_constants.default_limit

    local has_query = query ~= nil and query ~= ""
    local pattern = nil
    local count_stmt, count_err

    if has_query then
        pattern = "%" .. query:lower():gsub("\\", "\\\\"):gsub("%%", "\\%%"):gsub("_", "\\_") .. "%"
        count_stmt, count_err = sqlite:prepare([[
            SELECT COUNT(*)
            FROM bots b
            LEFT JOIN users u ON u.id = b.user_id
            WHERE LOWER(COALESCE(u.username, '')) LIKE ? ESCAPE '\'
                OR CAST(b.user_id AS TEXT) LIKE ? ESCAPE '\'
        ]])
    else
        count_stmt, count_err = sqlite:prepare("SELECT COUNT(*) FROM bots")
    end

    if not count_stmt then
        logs:write("error",
            string.format("[services/bots/store/list.lua] Не удалось подготовить запрос количества ботов. Ошибка: %s",
                tostring(count_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if has_query then
        count_stmt:bind_values(pattern, pattern)
    end

    local count_res = count_stmt:step()

    if count_res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/bots/store/list.lua] Ошибка подсчета количества ботов. Код: %s, Ошибка: %s",
                tostring(count_res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local total = count_stmt:get_value(0)
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local offset = (page - 1) * limit
    local stmt, err

    if has_query then
        stmt, err = sqlite:prepare([[
            SELECT b.id, b.user_id, b.enabled, b.model_slug, b.model_provider, b.thinking, b.run_every,
                b.notes, b.last_turn, b.last_tick_at, b.last_status, b.last_error, b.created_at, b.modules,
                u.username, u.money, u.energy, u.count_cells, u.captured_territories,
                u.wood, u.stone, u.iron, u.gold, u.limit_resources, u.limit_money
            FROM bots b
            LEFT JOIN users u ON u.id = b.user_id
            WHERE LOWER(COALESCE(u.username, '')) LIKE ? ESCAPE '\'
                OR CAST(b.user_id AS TEXT) LIKE ? ESCAPE '\'
            ORDER BY b.id ASC
            LIMIT ? OFFSET ?
        ]])
    else
        stmt, err = sqlite:prepare([[
            SELECT b.id, b.user_id, b.enabled, b.model_slug, b.model_provider, b.thinking, b.run_every,
                b.notes, b.last_turn, b.last_tick_at, b.last_status, b.last_error, b.created_at, b.modules,
                u.username, u.money, u.energy, u.count_cells, u.captured_territories,
                u.wood, u.stone, u.iron, u.gold, u.limit_resources, u.limit_money
            FROM bots b
            LEFT JOIN users u ON u.id = b.user_id
            ORDER BY b.id ASC
            LIMIT ? OFFSET ?
        ]])
    end

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/list.lua] Не удалось подготовить запрос списка ботов. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if has_query then
        stmt:bind_values(pattern, pattern, limit, offset)
    else
        stmt:bind_values(limit, offset)
    end

    local bots = {}

    for row in stmt:nrows() do
        bots[#bots + 1] = row
    end

    return {
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        bots = bots
    }
end

return list