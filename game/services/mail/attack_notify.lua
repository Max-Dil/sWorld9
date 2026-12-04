-- game/services/mail/attack_notify.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local conversations_get_or_create_direct = require("services.mail.conversations.get_or_create_direct")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local mail_settings_expires_at = require("services.mail.settings.expires_at")

local attack_notify = function (attacker_id, defender_id, attacker_name, tx, ty, unit_name)
    if type(attacker_id) ~= "number" or attacker_id % 1 ~= 0 or type(defender_id) ~= "number" or defender_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/attack_notify.lua] Некорректные id. attacker_id: %s, defender_id: %s",
                tostring(attacker_id), tostring(defender_id)))
        return nil, "mail.send_failed"
    end

    if attacker_id == defender_id then
        logs:write("warning", string.format(
            "[services/mail/attack_notify.lua] Атакующий и защитник совпадают. user_id: %d",
                attacker_id))
        return nil, "mail.send_failed"
    end

    if type(attacker_name) ~= "string" or attacker_name == "" then
        attacker_name = tostring(attacker_id)
    end

    local conversation_id, conv_err = conversations_get_or_create_direct(attacker_id, defender_id)

    if not conversation_id then
        logs:write("error", string.format(
            "[services/mail/attack_notify.lua] Не удалось получить диалог. attacker_id: %d, defender_id: %d, код: %s",
                attacker_id, defender_id, tostring(conv_err)))
        return nil, "mail.send_failed"
    end

    local data = nil

    if type(tx) == "number" and type(ty) == "number" then
        local ok, encoded = pcall(cjson.encode, {
            x = tx,
            y = ty,
            unit_name = type(unit_name) == "string" and unit_name or nil
        })

        if ok then
            data = encoded
        end
    end

    local message_id, ins_err = mail_insert_insert_message(
        conversation_id, attacker_id, attacker_name, "attack", nil, nil, data, mail_settings_expires_at())

    if not message_id then
        logs:write("error", string.format(
            "[services/mail/attack_notify.lua] Не удалось вставить сообщение. attacker_id: %d, defender_id: %d, код: %s",
                attacker_id, defender_id, tostring(ins_err)))
        return nil, "mail.send_failed"
    end

    local ok_unread, unread_err = mail_insert_mark_unread(conversation_id, defender_id)

    if not ok_unread then
        logs:write("error", string.format(
            "[services/mail/attack_notify.lua] Не удалось пометить непрочитанным. defender_id: %d, conversation_id: %d, код: %s",
                defender_id, conversation_id, tostring(unread_err)))
        return nil, "mail.send_failed"
    end

    mail_insert_push_mail_new(defender_id, {
        conversation_id = conversation_id,
        kind = "direct",
        peer_name = attacker_name,
        id = message_id,
        sender_id = attacker_id,
        from_name = attacker_name,
        message_kind = "attack",
        subject = nil,
        body = nil,
        data = data,
        created_at = os.time()
    })

    logs:write("info", string.format(
        "[services/mail/attack_notify.lua] Уведомление об атаке отправлено. attacker_id: %d, defender_id: %d, conversation_id: %d",
            attacker_id, defender_id, conversation_id))

    return conversation_id
end

return attack_notify