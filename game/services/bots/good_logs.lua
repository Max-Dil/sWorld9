-- game/services/bots/good_logs.lua
local logs = require("luhtp.logs")
local fs = require("lunet.fs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")

local MAX_READ = 4194304
local MAX_ENTRIES = 2000
local MAX_PAYLOAD = 8192
local SCOPE = "services/bots/good_logs.lua"

local bot_id_valid = function (bot_id)
    return type(bot_id) == "number" and bot_id % 1 == 0 and bot_id > 0
end

local level_of = function (bot_id)
    return "bot_" .. tostring(bot_id)
end

local path_of = function (bot_id)
    return "logs/bot_" .. tostring(bot_id) .. ".log"
end

local bakpath_of = function (bot_id)
    return "logs/bot_" .. tostring(bot_id) .. ".bak.log"
end

local user_bot_id = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[%s] Некорректный user_id для поиска бота. user_id: %s",
                SCOPE, tostring(user_id)))
        return nil, "bots.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT id FROM bots WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[%s] Не удалось подготовить запрос бота по user_id. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local bot_id = stmt:get_value(0)

        if bot_id_valid(bot_id) then
            return bot_id
        end

        logs:write("error", string.format(
            "[%s] Некорректный id бота в базе. user_id: %d, bot_id: %s",
                SCOPE, user_id, tostring(bot_id)))
        return nil, "bots.id_invalid"
    elseif res == sqlite.DONE then
        return nil, "bots.not_found"
    end

    logs:write("error", string.format(
        "[%s] Ошибка чтения бота по user_id. user_id: %d, код: %s, ошибка: %s",
            SCOPE, user_id, tostring(res), tostring(sqlite:errmsg())))

    return nil, "common.execute_failed"
end

local log_action = function (bot_id, action_id, payload)
    if not bot_id_valid(bot_id) then
        logs:write("warning", string.format(
            "[%s] Некорректный id бота при записи действия. bot_id: %s",
                SCOPE, tostring(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(action_id) ~= "string" or action_id:match("^[%a_][%w_]*$") == nil then
        logs:write("warning", string.format(
            "[%s] Некорректный id действия при записи. bot_id: %d, action_id: %s",
                SCOPE, bot_id, tostring(action_id)))
        return nil, "bots.action_invalid"
    end

    if type(payload) ~= "table" then
        payload = {}
    end

    local ok, encoded = pcall(cjson.encode, payload)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[%s] Не удалось закодировать действие бота. bot_id: %d, action_id: %s, ошибка: %s",
                SCOPE, bot_id, action_id, tostring(encoded)))
        return nil, "bots.log_encode_failed"
    end

    if #encoded > MAX_PAYLOAD then
        logs:write("warning", string.format(
            "[%s] Действие бота слишком большое и не записано. bot_id: %d, action_id: %s, размер: %d",
                SCOPE, bot_id, action_id, #encoded))
        return nil, "bots.log_too_large"
    end

    logs:write(level_of(bot_id), action_id .. "|" .. encoded)

    return true
end

local read_file = function (path)
    local stat = fs.stat(path)

    if not stat then
        return ""
    end

    local fd, open_err = fs.open(path, "r")

    if not fd then
        logs:write("error", string.format(
            "[%s] Не удалось открыть файл лога действий. path: %s, ошибка: %s",
                SCOPE, path, tostring(open_err)))
        return nil, "bots.log_read_failed"
    end

    local size = type(stat.size) == "number" and stat.size or 0
    local data = ""

    if size > 0 then
        local read_ok, chunk = pcall(fs.read, fd, size)

        if read_ok and type(chunk) == "string" then
            data = chunk
        else
            fs.close(fd)
            logs:write("error", string.format(
                "[%s] Не удалось прочитать файл лога действий. path: %s, размер: %d",
                    SCOPE, path, size))
            return nil, "bots.log_read_failed"
        end
    end

    fs.close(fd)

    return data
end

local read_text = function (bot_id)
    if not bot_id_valid(bot_id) then
        return nil, "bots.id_invalid"
    end

    local old, old_err = read_file(bakpath_of(bot_id))

    if not old then
        return nil, old_err
    end

    local current, current_err = read_file(path_of(bot_id))

    if not current then
        return nil, current_err
    end

    local data = old .. current

    if #data > MAX_READ then
        data = data:sub(#data - MAX_READ + 1)
        local cut = data:find("\n", 1, true)

        if cut then
            data = data:sub(cut + 1)
        end
    end

    return data
end

local parse_line = function (line)
    local ts, action_id, body = line:match("^%[(.-)%] ([%a_][%w_]*)|(.*)$")

    if not ts then
        return nil
    end

    local ok, payload = pcall(cjson.decode, body)

    if not ok or type(payload) ~= "table" then
        return nil
    end

    return ts, action_id, payload
end

local read_actions = function (bot_id)
    local text, err = read_text(bot_id)

    if not text then
        return nil, err
    end

    if text == "" then
        return {}
    end

    local entries = {}
    local seq = 0
    local bad = 0
    local start = 1

    while start <= #text and #entries < MAX_ENTRIES do
        local stop = text:find("\n", start, true)
        local line

        if stop then
            line = text:sub(start, stop - 1)
            start = stop + 1
        else
            line = text:sub(start)
            start = #text + 1
        end

        if #line > 0 then
            local ts, action_id, payload = parse_line(line)

            if ts then
                seq = seq + 1
                entries[#entries + 1] = {
                    seq = seq,
                    ts = ts,
                    act = action_id,
                    payload = payload
                }
            else
                bad = bad + 1
            end
        end
    end

    if bad > 0 then
        logs:write("warning", string.format(
            "[%s] Часть строк лога действий не разобрана. bot_id: %d, строк: %d",
                SCOPE, bot_id, bad))
    end

    return entries
end

local undone_set = function (entries)
    local undone = {}

    for i = 1, #entries do
        local entry = entries[i]

        if entry.act == "undo" and type(entry.payload.seqs) == "table" then
            local seqs = entry.payload.seqs

            for j = 1, #seqs do
                if type(seqs[j]) == "number" then
                    undone[seqs[j]] = true
                end
            end
        end
    end

    return undone
end

local mutations = function (entries)
    local undone = undone_set(entries)
    local list_out = {}

    for i = 1, #entries do
        local entry = entries[i]

        if entry.act ~= "undo" and not undone[entry.seq] then
            list_out[#list_out + 1] = entry
        end
    end

    return list_out
end

local last_actions = function (bot_id, count)
    if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 50 then
        logs:write("warning", string.format(
            "[%s] Некорректное количество действий для отмены. bot_id: %s, count: %s",
                SCOPE, tostring(bot_id), tostring(count)))
        return nil, "bots.count_invalid"
    end

    local entries, err = read_actions(bot_id)

    if not entries then
        return nil, err
    end

    local pending = mutations(entries)
    local picked = {}

    for i = #pending, 1, -1 do
        picked[#picked + 1] = pending[i]

        if #picked >= count then
            break
        end
    end

    return picked
end

local list = function (bot_id, page, limit)
    if not bot_id_valid(bot_id) then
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

    local entries, err = read_actions(bot_id)

    if not entries then
        return nil, err
    end

    local undone = undone_set(entries)
    local total = #entries
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local index = total - (page - 1) * limit
    local actions = {}

    for i = 1, limit do
        if index < 1 then
            break
        end

        local entry = entries[index]

        actions[#actions + 1] = {
            seq = entry.seq,
            ts = entry.ts,
            act = entry.act,
            payload = entry.payload,
            undone = entry.act ~= "undo" and undone[entry.seq] == true
        }

        index = index - 1
    end

    return {
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        actions = actions
    }
end

local exports = {}

exports.level_of = level_of
exports.path_of = path_of
exports.user_bot_id = user_bot_id
exports.log_action = log_action
exports.read_actions = read_actions
exports.last_actions = last_actions
exports.list = list

return exports