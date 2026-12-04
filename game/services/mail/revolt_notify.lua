-- game/services/mail/revolt_notify.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local conversations_get_or_create_direct = require("services.mail.conversations.get_or_create_direct")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local mail_settings_expires_at = require("services.mail.settings.expires_at")

local revolt_notify = function (revolter_id, capturer_id, revolter_name, x, y)
    if type(revolter_id) ~= "number" or revolter_id % 1 ~= 0 or type(capturer_id) ~= "number" or capturer_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/revolt_notify.lua] Некорректные id. revolter_id: %s, capturer_id: %s",
                tostring(revolter_id), tostring(capturer_id)))
        return nil, "mail.send_failed"
    end

    if revolter_id == capturer_id then
        logs:write("warning",
            string.format("[services/mail/revolt_notify.lua] Восставший и захватчик совпадают. user_id: %d",
                revolter_id))
        return nil, "mail.send_failed"
    end

    if type(revolter_name) ~= "string" or revolter_name == "" then
        revolter_name = tostring(revolter_id)
    end

    local conversation_id, conv_err = conversations_get_or_create_direct(revolter_id, capturer_id)

    if not conversation_id then
        logs:write("error", string.format(
            "[services/mail/revolt_notify.lua] Не удалось получить диалог. revolter_id: %d, capturer_id: %d, код: %s",
                revolter_id, capturer_id, tostring(conv_err)))
        return nil, "mail.send_failed"
    end

    local data = nil

    if type(x) == "number" and type(y) == "number" then
        local ok, encoded = pcall(cjson.encode, {
            x = x,
            y = y
        })

        if ok then
            data = encoded
        end
    end

    local message_id, ins_err = mail_insert_insert_message(
        conversation_id, revolter_id, revolter_name, "revolt", nil, nil, data, mail_settings_expires_at())

    if not message_id then
        logs:write("error", string.format(
            "[services/mail/revolt_notify.lua] Не удалось вставить сообщение. revolter_id: %d, capturer_id: %d, код: %s",
                revolter_id, capturer_id, tostring(ins_err)))
        return nil, "mail.send_failed"
    end

    local ok_unread, unread_err = mail_insert_mark_unread(conversation_id, capturer_id)

    if not ok_unread then
        logs:write("error", string.format(
            "[services/mail/revolt_notify.lua] Не удалось пометить непрочитанным. capturer_id: %d, conversation_id: %d, код: %s",
                capturer_id, conversation_id, tostring(unread_err)))
        return nil, "mail.send_failed"
    end

    mail_insert_push_mail_new(capturer_id, {
        conversation_id = conversation_id,
        kind = "direct",
        peer_name = revolter_name,
        id = message_id,
        sender_id = revolter_id,
        from_name = revolter_name,
        message_kind = "revolt",
        subject = nil,
        body = nil,
        data = data,
        created_at = os.time()
    })

    logs:write("info", string.format(
        "[services/mail/revolt_notify.lua] Уведомление о восстании отправлено. revolter_id: %d, capturer_id: %d, conversation_id: %d",
            revolter_id, capturer_id, conversation_id))

    return conversation_id
end

return revolt_notify