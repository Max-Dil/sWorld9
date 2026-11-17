-- game/services/mail/search.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local MAX_RESULTS = 10
local MAX_NAME = 64

local search = function (user_id, name)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/search.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "mail.search_failed"
    end

    if type(name) ~= "string" then
        logs:write("warning", string.format(
            "[services/mail/search.lua] Некорректный тип имени для поиска. тип: %s",
                type(name)))
        return nil, "mail.recipient_invalid"
    end

    name = name:match("^%s*(.-)%s*$")

    if name == "" then
        logs:write("warning",
            "[services/mail/search.lua] Пустое имя для поиска")
        return nil, "mail.recipient_invalid"
    end

    if #name > MAX_NAME then
        name = name:sub(1, MAX_NAME)
    end

    local stmt, err = sqlite:prepare([[
        SELECT id, username
        FROM users
        WHERE username LIKE ? AND id != ?
        ORDER BY username
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/search.lua] Не удалось подготовить запрос поиска. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.search_failed"
    end

    stmt:bind_values("%" .. name .. "%", user_id, MAX_RESULTS)

    local users = {}
    local total = 0

    for row in stmt:nrows() do
        if type(row.id) == "number" and type(row.username) == "string" then
            total = total + 1
            users[total] = {
                id = row.id,
                username = row.username
            }
        end
    end

    logs:write("info", string.format(
        "[services/mail/search.lua] Поиск выполнен. user_id: %d, запрос: %s, найдено: %d",
            user_id, name, total))

    return users
end

return search
