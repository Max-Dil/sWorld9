-- game/services/mail/send.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local resolve = require("services.mail.resolve")
local price = require("services.mail.price")
local conversations_get_or_create_direct = require("services.mail.conversations.get_or_create_direct")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local mail_settings_expires_at = require("services.mail.settings.expires_at")
local user_get_key = require("services.user.get_key")
local profanity = require("libs.profanity")
local quest_progress_add = require("services.quests.progress.add")

local get_cooldown = function ()
    local cooldown = config.get_number("MAIL_SEND_COOLDOWN") or 3

    if type(cooldown) ~= "number" or cooldown < 0 or cooldown > 60 then
        cooldown = 3
    end

    return cooldown
end

local check_cooldown = function (user_id, cooldown)
    local stmt, err = sqlite:prepare([[
        SELECT created_at
        FROM messages
        WHERE sender_id = ? AND kind = 'message'
        ORDER BY id DESC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/send.lua] Не удалось подготовить запрос проверки кулдауна. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "mail.send_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local last_at = stmt:get_value(0)

        if type(last_at) == "number" then
            local passed = os.time() - last_at

            if passed < cooldown then
                logs:write("warning", string.format(
                    "[services/mail/send.lua] Слишком частая отправка. user_id: %d, прошло: %d с, кулдаун: %d с",
                        user_id, passed, cooldown))
                return nil, "mail.cooldown"
            end
        end

        return true
    elseif res == sqlite.DONE then
        return true
    else
        logs:write("error", string.format(
            "[services/mail/send.lua] Ошибка чтения кулдауна. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.send_failed"
    end
end

local send = function (user_id, recipient, body)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/send.lua] Некорректный id отправителя. user_id: %s",
                tostring(user_id)))
        return nil, "mail.recipient_invalid"
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[services/mail/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        return nil, "mail.body_invalid"
    end

    if #body > 1000 then
        logs:write("warning", string.format(
            "[services/mail/send.lua] Сообщение слишком длинное. user_id: %d, размер: %d",
                user_id, #body))
        return nil, "mail.body_invalid"
    end

    local cooldown = get_cooldown()

    if cooldown > 0 then
        local ok_cooldown, cooldown_err = check_cooldown(user_id, cooldown)

        if not ok_cooldown then
            return nil, cooldown_err
        end
    end

    local filtered, hits = profanity.filter(body)

    if type(filtered) ~= "string" or filtered == "" then
        logs:write("warning", string.format(
            "[services/mail/send.lua] Не удалось отфильтровать сообщение. user_id: %d",
                user_id))
        return nil, "mail.body_invalid"
    end

    body = filtered

    if hits > 0 then
        logs:write("info", string.format(
            "[services/mail/send.lua] Сработал фильтр мата. user_id: %d, замен: %d",
                user_id, hits))
    end

    local peer_id, _, resolve_err = resolve(user_id, recipient)

    if not peer_id then
        return nil, resolve_err
    end

    local cost, cost_err = price(user_id, peer_id)

    if not cost then
        return nil, cost_err
    end

    local sender_name, name_err = user_get_key(user_id, "username")

    if not sender_name or type(sender_name) ~= "string" then
        logs:write("warning", string.format(
            "[services/mail/send.lua] Не удалось получить имя отправителя. user_id: %d, ошибка: %s",
                user_id, tostring(name_err)))
        sender_name = nil
    end

    local tx_error
    local conversation_id
    local message_id
    local created_at

    local tx_callback = function ()
        local ok_pay, pay_err = user_pay(user_id, { money = cost })

        if not ok_pay then
            tx_error = "mail.cost_failed"
            logs:write("warning", string.format(
                "[services/mail/send.lua] Не удалось списать монеты. user_id: %d, cost: %d, ошибка: %s",
                    user_id, cost, tostring(pay_err)))
            error(tx_error)
        end

        local conv_id, conv_err = conversations_get_or_create_direct(user_id, peer_id)

        if not conv_id then
            tx_error = conv_err or "mail.send_failed"
            logs:write("error", string.format(
                "[services/mail/send.lua] Не удалось получить диалог. user_id: %d, peer_id: %d, ошибка: %s",
                    user_id, peer_id, tostring(conv_err)))
            error(tx_error)
        end

        local msg_id, ins_err = mail_insert_insert_message(
            conv_id, user_id, sender_name, "message", nil, body, nil, mail_settings_expires_at())

        if not msg_id then
            tx_error = "mail.send_failed"
            logs:write("error", string.format(
                "[services/mail/send.lua] Не удалось вставить сообщение. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conv_id, tostring(ins_err)))
            error(tx_error)
        end

        local ok_unread, unread_err = mail_insert_mark_unread(conv_id, peer_id)

        if not ok_unread then
            tx_error = "mail.send_failed"
            logs:write("error", string.format(
                "[services/mail/send.lua] Не удалось пометить непрочитанным. conversation_id: %d, peer_id: %d, ошибка: %s",
                    conv_id, peer_id, tostring(unread_err)))
            error(tx_error)
        end

        conversation_id = conv_id
        message_id = msg_id
        created_at = os.time()
    end

    local ok, err = transaction("services/mail/send.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error", string.format(
            "[services/mail/send.lua] Ошибка отправки сообщения. user_id: %d, peer_id: %d, ошибка: %s",
                user_id, peer_id, message))

        return nil, "mail.send_failed"
    end

    mail_insert_push_mail_new(peer_id, {
        conversation_id = conversation_id,
        kind = "direct",
        peer_name = sender_name,
        id = message_id,
        sender_id = user_id,
        from_name = sender_name,
        message_kind = "message",
        subject = nil,
        body = body,
        data = nil,
        created_at = created_at
    })

    logs:write("info", string.format(
        "[services/mail/send.lua] Сообщение отправлено. user_id: %d, peer_id: %d, conversation_id: %d, cost: %d",
            user_id, peer_id, conversation_id, cost))

    quest_progress_add(user_id, "private_message", 1)

    error("проверка ci / cd")
    return conversation_id, peer_id, cost, message_id, created_at
end

return send