-- game/services/mail/insert.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local messages = require("rest.ws.modules.messages")

local insert_message = function (conversation_id, sender_id, from_name, kind, subject, body, data, expires_at)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/insert.lua] Некорректный id диалога. conversation_id: %s",
                tostring(conversation_id)))
        return nil, "mail.insert_failed"
    end

    local res, err = sqlite:execute([[
        INSERT INTO messages (
            conversation_id, sender_id, from_name, kind, subject, body, data, created_at, expires_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]],
        conversation_id,
        sender_id,
        from_name,
        kind,
        subject,
        body,
        data,
        os.time(),
        expires_at)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/insert.lua] Не удалось вставить сообщение. conversation_id: %d, код: %s, ошибка: %s",
                conversation_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "mail.insert_failed"
    end

    local message_id = sqlite.db:last_insert_rowid()

    if type(message_id) ~= "number" then
        logs:write("error",
            "[services/mail/insert.lua] Не удалось получить id сообщения")
        return nil, "mail.insert_failed"
    end

    return message_id
end

local mark_unread = function (conversation_id, user_id)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 or type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return nil, "mail.insert_failed"
    end

    local res, err = sqlite:execute([[
        UPDATE conversation_members
        SET unread = unread + 1
        WHERE conversation_id = ? AND user_id = ?
    ]], conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/insert.lua] Не удалось увеличить счётчик непрочитанных. conversation_id: %d, user_id: %d, ошибка: %s",
                conversation_id, user_id, tostring(err or sqlite:errmsg())))
        return nil, "mail.insert_failed"
    end

    return true
end

local push_mail_new = function (user_id, payload)
    messages.send(user_id, {
        type = "mail_new",
        data = payload
    })
end

local exports = {}

exports.insert_message = insert_message
exports.mark_unread = mark_unread
exports.push_mail_new = push_mail_new

return exports