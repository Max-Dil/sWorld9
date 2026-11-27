-- game/services/bots/store.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_config = require("services.bots.config")

local busy = {}

local thinking_valid = { [""] = true, low = true, medium = true, high = true }

local normalize_thinking = function (thinking)
    if type(thinking) ~= "string" or not thinking_valid[thinking] then
        return nil
    end

    return thinking
end

local get = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning", string.format(
            "[services/bots/store.lua] Некорректный id бота. bot_id: %s",
                tostring(bot_id)))
        return nil, "bots.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT * FROM bots WHERE id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос бота. bot_id: %d, ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(bot_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_named_values()
    elseif res == sqlite.DONE then
        return nil, "bots.not_found"
    else
        logs:write("error", string.format(
            "[services/bots/store.lua] Ошибка чтения бота. bot_id: %d, код: %s, ошибка: %s",
                bot_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

local list = function (page, limit, query)
    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        return nil, "admin.limit_invalid"
    end

    if query ~= nil and (type(query) ~= "string" or #query > 64) then
        return nil, "admin.query_invalid"
    end

    page = page or 1
    limit = limit or 50

    local count_stmt, count_err = sqlite:prepare("SELECT COUNT(*) FROM bots")

    if not count_stmt then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос количества ботов. ошибка: %s",
                tostring(count_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    count_stmt:step()

    local total = count_stmt:get_value(0)
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local offset = (page - 1) * limit

    local stmt, err = sqlite:prepare([[
        SELECT b.id, b.user_id, b.enabled, b.model_slug, b.model_provider, b.thinking, b.notes,
            b.last_turn, b.last_tick_at, b.last_status, b.last_error, b.created_at,
            u.username, u.money, u.energy, u.count_cells, u.captured_territories,
            u.wood, u.stone, u.iron, u.gold, u.limit_resources, u.limit_money
        FROM bots b
        LEFT JOIN users u ON u.id = b.user_id
        ORDER BY b.id ASC
        LIMIT ? OFFSET ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос списка ботов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(limit, offset)

    local bots = {}
    local lowered = query and query:lower() or nil

    for row in stmt:nrows() do
        local take = true

        if lowered then
            local name = type(row.username) == "string" and row.username:lower() or ""
            local uid = tostring(row.user_id)

            take = name:find(lowered, 1, true) ~= nil or uid:find(query, 1, true) ~= nil
        end

        if take then
            bots[#bots + 1] = row
        end
    end

    return {
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        bots = bots
    }
end

local alloc_user_id = function ()
    local base = bots_config.id_base()

    local stmt, err = sqlite:prepare("SELECT MAX(user_id) FROM bots")

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос максимума id. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:step()

    local max_id = stmt:get_value(0)

    if type(max_id) ~= "number" or max_id < base then
        return base
    end

    return max_id + 1
end

local insert = function (user_id, model_slug, model_provider, notes, now, thinking)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return nil, "common.user_id_invalid"
    end

    if type(model_slug) ~= "string" or model_slug == "" or #model_slug > 128 then
        return nil, "bots.model_invalid"
    end

    if model_provider ~= nil and (type(model_provider) ~= "string" or #model_provider > 64) then
        return nil, "bots.provider_invalid"
    end

    thinking = normalize_thinking(thinking)

    if not thinking then
        return nil, "bots.thinking_invalid"
    end

    if type(notes) ~= "string" then
        notes = ""
    end

    if #notes > 4000 then
        return nil, "bots.notes_too_long"
    end

    local res, err = sqlite:execute([[
        INSERT INTO bots (user_id, enabled, model_slug, model_provider, thinking, notes, created_at)
        VALUES (?, 1, ?, ?, ?, ?, ?)
    ]], user_id, model_slug, model_provider, thinking, notes, now)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось создать бота. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.create_failed"
    end

    local bot_id = sqlite.db:last_insert_rowid()

    if type(bot_id) ~= "number" then
        logs:write("error", "[services/bots/store.lua] Не удалось получить id созданного бота")
        return nil, "bots.create_failed"
    end

    return bot_id
end

local update = function (bot_id, fields)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 then
        return nil, "bots.id_invalid"
    end

    if type(fields) ~= "table" or next(fields) == nil then
        return nil, "bots.nothing_to_update"
    end

    local sets = {}
    local values = {}

    if fields.enabled ~= nil then
        if type(fields.enabled) ~= "number" then
            return nil, "bots.enabled_invalid"
        end
        sets[#sets + 1] = "enabled = ?"
        values[#values + 1] = fields.enabled
    end

    if fields.model_slug ~= nil then
        if type(fields.model_slug) ~= "string" or fields.model_slug == "" or #fields.model_slug > 128 then
            return nil, "bots.model_invalid"
        end
        sets[#sets + 1] = "model_slug = ?"
        values[#values + 1] = fields.model_slug
    end

    if fields.model_provider ~= nil then
        local provider = fields.model_provider
        if type(provider) == "string" and provider == "" then
            provider = nil
        end
        if provider ~= nil and type(provider) ~= "string" then
            return nil, "bots.provider_invalid"
        end
        sets[#sets + 1] = "model_provider = ?"
        values[#values + 1] = provider
    end

    if fields.thinking ~= nil then
        local thinking = normalize_thinking(fields.thinking)

        if not thinking then
            return nil, "bots.thinking_invalid"
        end

        sets[#sets + 1] = "thinking = ?"
        values[#values + 1] = thinking
    end

    if fields.notes ~= nil then
        if type(fields.notes) ~= "string" or #fields.notes > 4000 then
            return nil, "bots.notes_too_long"
        end
        sets[#sets + 1] = "notes = ?"
        values[#values + 1] = fields.notes
    end

    if #sets == 0 then
        return nil, "bots.nothing_to_update"
    end

    local sql = "UPDATE bots SET " .. table.concat(sets, ", ") .. " WHERE id = ?"
    values[#values + 1] = bot_id

    local res, err = sqlite:execute(sql, table.unpack(values, 1, #values))

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось обновить бота. bot_id: %d, ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.update_failed"
    end

    if sqlite:changes() == 0 then
        return nil, "bots.not_found"
    end

    return true
end

local delete = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 then
        return nil, "bots.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM bots WHERE id = ?", bot_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось удалить бота. bot_id: %d, ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.delete_failed"
    end

    if sqlite:changes() == 0 then
        return nil, "bots.not_found"
    end

    sqlite:execute("DELETE FROM bot_logs WHERE bot_id = ?", bot_id)

    return true
end

local set_run_result = function (bot_id, last_turn, status, error_text)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 then
        return
    end

    local res, err = sqlite:execute([[
        UPDATE bots SET last_turn = ?, last_tick_at = ?, last_status = ?, last_error = ?
        WHERE id = ?
    ]], last_turn, os.time(), status, error_text, bot_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось сохранить результат тика. bot_id: %d, ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
    end
end

local set_chat_seen = function (bot_id, chat_seen_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0
        or type(chat_seen_id) ~= "number" or chat_seen_id % 1 ~= 0 then
        return
    end

    sqlite:execute("UPDATE bots SET chat_seen_id = ? WHERE id = ?", chat_seen_id, bot_id)
end

local log_add = function (bot_id, tick_at, stage, level, text)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0
        or type(text) ~= "string" or text == "" then
        return
    end

    if #text > 6000 then
        text = text:sub(1, 6000) .. "...(обрезано)"
    end

    local res, err = sqlite:execute([[
        INSERT INTO bot_logs (bot_id, tick_at, stage, level, text, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
    ]], bot_id, tick_at, stage, level, text, os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось записать лог бота. bot_id: %d, ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
    end
end

local logs_list = function (bot_id, page, limit)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 then
        return nil, "bots.id_invalid"
    end

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        return nil, "admin.limit_invalid"
    end

    page = page or 1
    limit = limit or 50

    local count_stmt, count_err = sqlite:prepare("SELECT COUNT(*) FROM bot_logs WHERE bot_id = ?")

    if not count_stmt then
        return nil, "common.prepare_failed"
    end

    count_stmt:bind_values(bot_id)
    count_stmt:step()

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
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос логов. bot_id: %d, ошибка: %s",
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

local list_enabled = function ()
    local stmt, err = sqlite:prepare([[
        SELECT b.id, b.user_id, b.model_slug, b.model_provider, b.thinking, b.notes,
            b.last_turn, b.chat_seen_id, u.username, u.count_cells
        FROM bots b
        LEFT JOIN users u ON u.id = b.user_id
        WHERE b.enabled = 1
        ORDER BY b.id ASC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/store.lua] Не удалось подготовить запрос активных ботов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local bots = {}

    for row in stmt:nrows() do
        bots[#bots + 1] = row
    end

    return bots
end

local is_busy = function (bot_id)
    return busy[bot_id] == true
end

local set_busy = function (bot_id)
    if busy[bot_id] then
        return false
    end

    busy[bot_id] = true
    return true
end

local clear_busy = function (bot_id)
    busy[bot_id] = nil
end

local count = function ()
    local stmt = sqlite:prepare("SELECT COUNT(*) FROM bots")

    if not stmt then
        return 0
    end

    stmt:step()

    local total = stmt:get_value(0)

    return type(total) == "number" and total or 0
end

local exports = {}

exports.get = get
exports.list = list
exports.alloc_user_id = alloc_user_id
exports.insert = insert
exports.update = update
exports.delete = delete
exports.set_run_result = set_run_result
exports.set_chat_seen = set_chat_seen
exports.log_add = log_add
exports.logs_list = logs_list
exports.list_enabled = list_enabled
exports.is_busy = is_busy
exports.set_busy = set_busy
exports.clear_busy = clear_busy
exports.count = count

return exports