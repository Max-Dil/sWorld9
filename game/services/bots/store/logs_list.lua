-- game/services/bots/store/logs_list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local logs_list = function (bot_id, page, limit)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/logs_list.lua] Некорректный id бота при чтении логов. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning",
            string.format("[services/bots/store/logs_list.lua] Некорректная страница логов. Bot_ID: %d, Page: %s",
                bot_id, tostring(page)))
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > store_constants.max_limit) then
        logs:write("warning",
            string.format("[services/bots/store/logs_list.lua] Некорректный лимит логов. Bot_ID: %d, Limit: %s",
                bot_id, tostring(limit)))
        return nil, "admin.limit_invalid"
    end

    page = page or store_constants.default_page
    limit = limit or store_constants.default_limit

    local count_stmt, count_err = sqlite:prepare("SELECT COUNT(*) FROM bot_logs WHERE bot_id = ?")

    if not count_stmt then
        logs:write("error",
            string.format("[services/bots/store/logs_list.lua] Не удалось подготовить запрос количества логов. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(count_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    count_stmt:bind_values(bot_id)
    local count_res = count_stmt:step()

    if count_res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/bots/store/logs_list.lua] Ошибка подсчета логов бота. Bot_ID: %d, Код: %s, Ошибка: %s",
                bot_id, tostring(count_res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local total = count_stmt:get_value(0)
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local stmt, err = sqlite:prepare([[
        SELECT id, tick_at, stage, level, text, created_at
        FROM bot_logs
        WHERE bot_id = ?
        ORDER BY id DESC
        LIMIT ? OFFSET ?
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/logs_list.lua] Не удалось подготовить запрос логов. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(bot_id, limit, (page - 1) * limit)

    local entries = {}

    for row in stmt:nrows() do
        entries[#entries + 1] = row
    end

    return {
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        logs = entries
    }
end

return logs_list