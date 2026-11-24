-- game/services/mail/pact_notify.lua
local logs = require("luhtp.logs")
local conversations = require("services.mail.conversations")
local insert = require("services.mail.insert")
local settings = require("services.mail.settings")

local notify = function (from_id, to_id, from_name, data)
    if type(from_id) ~= "number" or from_id % 1 ~= 0 or type(to_id) ~= "number" or to_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/pact_notify.lua] Некорректные id. from_id: %s, to_id: %s",
                tostring(from_id), tostring(to_id)))
        return nil, "mail.send_failed"
    end

    if from_id == to_id then
        logs:write("warning", string.format(
            "[services/mail/pact_notify.lua] Отправитель и получатель совпадают. user_id: %d",
                from_id))
        return nil, "mail.send_failed"
    end

    if type(from_name) ~= "string" or from_name == "" then
        from_name = tostring(from_id)
    end

    local conversation_id, conv_err = conversations.get_or_create_direct(from_id, to_id)

    if not conversation_id then
        logs:write("error", string.format(
            "[services/mail/pact_notify.lua] Не удалось получить диалог. from_id: %d, to_id: %d, код: %s",
                from_id, to_id, tostring(conv_err)))
        return nil, conv_err or "mail.send_failed"
    end

    local message_id, ins_err = insert.insert_message(
        conversation_id, from_id, from_name, "pact", nil, nil, data, settings.expires_at())

    if not message_id then
        logs:write("error", string.format(
            "[services/mail/pact_notify.lua] Не удалось вставить сообщение. from_id: %d, to_id: %d, код: %s",
                from_id, to_id, tostring(ins_err)))
        return nil, "mail.send_failed"
    end

    local ok_unread, unread_err = insert.mark_unread(conversation_id, to_id)

    if not ok_unread then
        logs:write("error", string.format(
            "[services/mail/pact_notify.lua] Не удалось пометить непрочитанным. to_id: %d, conversation_id: %d, код: %s",
                to_id, conversation_id, tostring(unread_err)))
        return nil, "mail.send_failed"
    end

    return {
        user_id = to_id,
        payload = {
            conversation_id = conversation_id,
            kind = "direct",
            peer_name = from_name,
            id = message_id,
            sender_id = from_id,
            from_name = from_name,
            message_kind = "pact",
            subject = nil,
            body = nil,
            data = data,
            created_at = os.time()
        }
    } -- TODO: проверитьчто реально нужно возращать
end

return notify