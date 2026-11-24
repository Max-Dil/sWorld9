-- game/services/mail/broadcast.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local system_send = require("services.mail.system_send")

local append_filter = function (where, binds, sql, value)
    where[#where + 1] = sql
    binds[#binds + 1] = value
end

local broadcast = function (opts)
    if type(opts) ~= "table" then
        logs:write("warning",
            "[services/mail/broadcast.lua] Опции рассылки не являются таблицей")
        return nil, "mail.broadcast_filter_invalid"
    end

    local subject = opts.subject

    if type(subject) ~= "string" or subject == "" then
        logs:write("warning",
            "[services/mail/broadcast.lua] Некорректная тема рассылки")
        return nil, "mail.broadcast_subject_invalid"
    end

    if #subject > 120 then
        logs:write("warning", string.format(
            "[services/mail/broadcast.lua] Тема рассылки слишком длинная. размер: %d",
                #subject))
        return nil, "mail.broadcast_subject_invalid"
    end

    local body = opts.body

    if type(body) ~= "string" or body == "" then
        logs:write("warning",
            "[services/mail/broadcast.lua] Некорректное тело рассылки")
        return nil, "mail.broadcast_body_invalid"
    end

    if #body > 4000 then
        logs:write("warning", string.format(
            "[services/mail/broadcast.lua] Тело рассылки слишком длинное. размер: %d",
                #body))
        return nil, "mail.broadcast_body_invalid"
    end

    local filters = {
        min_cells = opts.min_cells,
        max_cells = opts.max_cells,
        min_money = opts.min_money,
        max_money = opts.max_money,
        min_military = opts.min_military,
        max_military = opts.max_military,
        ideology = opts.ideology
    }

    for name, value in pairs(filters) do
        if value ~= nil and (type(value) ~= "number" or value % 1 ~= 0) then
            logs:write("warning", string.format(
                "[services/mail/broadcast.lua] Некорректный фильтр. имя: %s, значение: %s",
                    name, tostring(value)))
            return nil, "mail.broadcast_filter_invalid"
        end
    end

    local search = opts.search

    if search ~= nil and (type(search) ~= "string" or #search > 64) then
        logs:write("warning", string.format(
            "[services/mail/broadcast.lua] Некорректная строка поиска. размер: %s",
                tostring(type(search) == "string" and #search or nil)))
        return nil, "mail.broadcast_filter_invalid"
    end

    local where = {}
    local binds = {}

    if opts.min_cells ~= nil then append_filter(where, binds, "count_cells >= ?", opts.min_cells) end
    if opts.max_cells ~= nil then append_filter(where, binds, "count_cells <= ?", opts.max_cells) end
    if opts.min_money ~= nil then append_filter(where, binds, "money >= ?", opts.min_money) end
    if opts.max_money ~= nil then append_filter(where, binds, "money <= ?", opts.max_money) end
    if opts.min_military ~= nil then append_filter(where, binds, "military >= ?", opts.min_military) end
    if opts.max_military ~= nil then append_filter(where, binds, "military <= ?", opts.max_military) end
    if opts.ideology ~= nil then append_filter(where, binds, "ideology = ?", opts.ideology) end

    if search ~= nil and search ~= "" then
        append_filter(where, binds, "username IS NOT NULL AND username LIKE ?", "%" .. search .. "%")
    end

    local sql = "SELECT id, username FROM users"

    if #where > 0 then
        sql = sql .. " WHERE " .. table.concat(where, " AND ")
    end

    local stmt, err = sqlite:prepare(sql)

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/broadcast.lua] Не удалось подготовить запрос получателей. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.broadcast_failed"
    end

    if #binds > 0 then
        stmt:bind_values(table.unpack(binds))
    end

    local recipients = {}

    for row in stmt:nrows() do
        if type(row.id) == "number" and row.id % 1 == 0 then
            recipients[#recipients + 1] = row.id
        end
    end

    local sent = 0

    for i = 1, #recipients do
        local ok, serr = system_send(recipients[i], "system", subject, body, nil)

        if ok then
            sent = sent + 1
        else
            logs:write("error", string.format(
                "[services/mail/broadcast.lua] Не удалось отправить сообщение. user_id: %d, код: %s",
                    recipients[i], tostring(serr)))
        end
    end

    logs:write("admin", string.format(
        "[admin/broadcast] Выполнена рассылка. получателей: %d, отправлено: %d, тема: '%s'",
            #recipients, sent, subject))

    return true, { sent = sent } -- TODO: экономим gc, возращаем как одно значение без таблицы
end

return broadcast