-- game/services/mail/system_send.lua
local logs = require("luhtp.logs")
local conversations = require("services.mail.conversations")
local insert = require("services.mail.insert")
local settings = require("services.mail.settings")

local SYSTEM_NAME = "Администрация"

local system_send = function (user_id, kind, subject, body, data)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/system_send.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "mail.send_failed"
    end

    if kind ~= "report" and kind ~= "system" then
        logs:write("warning", string.format(
            "[services/mail/system_send.lua] Некорректный тип системного сообщения. user_id: %d, kind: %s",
                user_id, tostring(kind)))
        return nil, "mail.send_failed"
    end

    local conversation_id, conv_err = conversations.get_or_create_system(user_id)

    if not conversation_id then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось получить системный диалог. user_id: %d, код: %s",
                user_id, tostring(conv_err)))
        return nil, "mail.send_failed"
    end

    local message_id, ins_err = insert.insert_message(
        conversation_id, nil, SYSTEM_NAME, kind, subject, body, data, settings.expires_at())

    if not message_id then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось вставить сообщение. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(ins_err)))
        return nil, "mail.send_failed"
    end

    local ok_unread, unread_err = insert.mark_unread(conversation_id, user_id)

    if not ok_unread then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось пометить непрочитанным. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(unread_err)))
        return nil, "mail.send_failed"
    end

    insert.push_mail_new(user_id, {
        conversation_id = conversation_id,
        kind = "system",
        peer_name = SYSTEM_NAME,
        id = message_id,
        sender_id = nil,
        from_name = SYSTEM_NAME,
        message_kind = kind,
        subject = subject,
        body = body,
        data = data,
        created_at = os.time()
    })

    return conversation_id
end

return system_send