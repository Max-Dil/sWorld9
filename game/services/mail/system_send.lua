-- game/services/mail/system_send.lua
local logs = require("luhtp.logs")
local conversations_get_or_create_system = require("services.mail.conversations.get_or_create_system")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local mail_settings_expires_at = require("services.mail.settings.expires_at")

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

    local conversation_id, conv_err = conversations_get_or_create_system(user_id)

    if not conversation_id then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось получить системный диалог. user_id: %d, код: %s",
                user_id, tostring(conv_err)))
        return nil, "mail.send_failed"
    end

    local message_id, ins_err = mail_insert_insert_message(
        conversation_id, nil, "Администрация", kind, subject, body, data, mail_settings_expires_at())

    if not message_id then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось вставить сообщение. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(ins_err)))
        return nil, "mail.send_failed"
    end

    local ok_unread, unread_err = mail_insert_mark_unread(conversation_id, user_id)

    if not ok_unread then
        logs:write("error", string.format(
            "[services/mail/system_send.lua] Не удалось пометить непрочитанным. user_id: %d, conversation_id: %d, код: %s",
                user_id, conversation_id, tostring(unread_err)))
        return nil, "mail.send_failed"
    end

    mail_insert_push_mail_new(user_id, {
        conversation_id = conversation_id,
        kind = "system",
        peer_name = "Администрация",
        id = message_id,
        sender_id = nil,
        from_name = "Администрация",
        message_kind = kind,
        subject = subject,
        body = body,
        data = data,
        created_at = os.time()
    })

    return conversation_id
end

return system_send