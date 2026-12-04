-- game/services/mail/resolve.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get_user = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT id, username FROM users WHERE id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/resolve.lua] Не удалось подготовить запрос игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "mail.recipient_not_found"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0), stmt:get_value(1)
    elseif res == sqlite.DONE then
        return nil, "mail.recipient_not_found"
    else
        logs:write("error", string.format(
            "[services/mail/resolve.lua] Ошибка чтения игрока. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.recipient_not_found"
    end
end

local get_user_by_name = function (name)
    local stmt, err = sqlite:prepare([[
        SELECT id, username FROM users
        WHERE username = ? COLLATE NOCASE
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/resolve.lua] Не удалось подготовить запрос поиска по нику. имя: %s, ошибка: %s",
                name, tostring(err or sqlite:errmsg())))
        return nil, "mail.recipient_not_found"
    end

    stmt:bind_values(name)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0), stmt:get_value(1)
    elseif res == sqlite.DONE then
        return nil, "mail.recipient_not_found"
    else
        logs:write("error", string.format(
            "[services/mail/resolve.lua] Ошибка поиска по нику. имя: %s, код: %s, ошибка: %s",
                name, tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.recipient_not_found"
    end
end

local resolve = function (sender_id, recipient)
    if type(sender_id) ~= "number" or sender_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/resolve.lua] Некорректный id отправителя. sender_id: %s",
                tostring(sender_id)))
        return nil, nil, "mail.recipient_invalid"
    end

    if recipient == nil then
        logs:write("warning",
            string.format("[services/mail/resolve.lua] Получатель не задан"))
        return nil, nil, "mail.recipient_invalid"
    end

    local target_id

    if type(recipient) == "number" then
        if recipient % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/mail/resolve.lua] Некорректный id получателя. recipient: %s",
                    tostring(recipient)))
            return nil, nil, "mail.recipient_invalid"
        end
        target_id = recipient
    elseif type(recipient) == "string" then
        local name = recipient:match("^%s*(.-)%s*$")

        if name == "" then
            logs:write("warning",
                string.format("[services/mail/resolve.lua] Пустой ник получателя"))
            return nil, nil, "mail.recipient_invalid"
        end

        if name:match("^%d+$") then
            target_id = tonumber(name)
        else
            local found_id, found_name = get_user_by_name(name)

            if not found_id then
                logs:write("warning", string.format(
                    "[services/mail/resolve.lua] Игрок по нику не найден. имя: %s",
                        name))
                return nil, nil, "mail.recipient_not_found"
            end

            if found_id == sender_id then
                return nil, nil, "mail.self_send"
            end

            return found_id, found_name
        end
    else
        logs:write("warning", string.format(
            "[services/mail/resolve.lua] Некорректный тип получателя. тип: %s",
                type(recipient)))
        return nil, nil, "mail.recipient_invalid"
    end

    if target_id == sender_id then
        logs:write("warning", string.format(
            "[services/mail/resolve.lua] Отправка самому себе. user_id: %d",
                sender_id))
        return nil, nil, "mail.self_send"
    end

    local found_id, found_name = get_user(target_id)

    if not found_id then
        return nil, nil, "mail.recipient_not_found"
    end

    return found_id, found_name
end

return resolve