-- game/services/mail/insert/insert_message.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local insert_message = function (conversation_id, sender_id, from_name, kind, subject, body, data, expires_at)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/insert/insert_message.lua] Некорректный id диалога. conversation_id: %s",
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
            "[services/mail/insert/insert_message.lua] Не удалось вставить сообщение. conversation_id: %d, код: %s, ошибка: %s",
                conversation_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "mail.insert_failed"
    end

    local message_id = sqlite.db:last_insert_rowid()

    if type(message_id) ~= "number" then
        logs:write("error",
            string.format("[services/mail/insert/insert_message.lua] Не удалось получить id сообщения"))
        return nil, "mail.insert_failed"
    end

    return message_id
end

return insert_message