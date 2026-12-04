-- game/services/clans/chat_send.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_get_key = require("services.user.get_key")
local mail_insert_insert_message = require("services.mail.insert.insert_message")
local mail_insert_mark_unread = require("services.mail.insert.mark_unread")
local mail_insert_push_mail_new = require("services.mail.insert.push_mail_new")
local mail_settings_expires_at = require("services.mail.settings.expires_at")
local profanity = require("libs.profanity")
local quest_progress_add = require("services.quests.progress.add")

local check_cooldown = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT created_at
        FROM messages
        WHERE sender_id = ? AND kind = 'clan'
        ORDER BY id DESC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/chat_send.lua] Не удалось подготовить запрос кулдауна. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.chat_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local last_at = stmt:get_value(0)

        if type(last_at) == "number" then
            local passed = os.time() - last_at

            if passed < 2 then
                logs:write("warning", string.format(
                    "[services/clans/chat_send.lua] Слишком частая отправка. user_id: %d, прошло: %d с, кулдаун: %d с",
                        user_id, passed, 2))
                return nil, "clans.chat_cooldown"
            end
        end

        return true
    elseif res == sqlite.DONE then
        return true
    else
        logs:write("error", string.format(
            "[services/clans/chat_send.lua] Ошибка чтения кулдауна. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "clans.chat_failed"
    end
end

local chat_send = function (user_id, message)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/chat_send.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(message) ~= "string" then
        logs:write("warning", string.format(
            "[services/clans/chat_send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(message)))
        return nil, "clans.chat_message_invalid"
    end

    local body = message:match("^%s*(.-)%s*$")

    if type(body) ~= "string" or body == "" or #body > 200 then
        logs:write("warning", string.format(
            "[services/clans/chat_send.lua] Сообщение пустое или слишком длинное. user_id: %d, размер: %d",
                user_id, type(body) == "string" and #body or 0))
        return nil, "clans.chat_message_invalid"
    end

    local filtered, hits = profanity.filter(body)

    if type(filtered) ~= "string" or filtered == "" then
        logs:write("warning", string.format(
            "[services/clans/chat_send.lua] Не удалось отфильтровать сообщение. user_id: %d",
                user_id))
        return nil, "clans.chat_message_invalid"
    end

    body = filtered

    if hits > 0 then
        logs:write("info", string.format(
            "[services/clans/chat_send.lua] Сработал фильтр мата. user_id: %d, замен: %d",
                user_id, hits))
    end

    local ok_cooldown, cooldown_err = check_cooldown(user_id)

    if not ok_cooldown then
        return nil, cooldown_err
    end

    local conversation_id
    local clan_name
    local sender_name
    local message_id
    local created_at
    local pushes = {}
    local tx_error

    local tx_callback = function ()
        local member_stmt, member_err = sqlite:prepare([[
            SELECT cm.clan_id, c.chat_conversation_id, c.name AS clan_name
            FROM clan_members cm
            JOIN clans c ON c.id = cm.clan_id
            WHERE cm.user_id = ? AND cm.role != 'ex'
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.chat_failed"
            logs:write("error", string.format(
                "[services/clans/chat_send.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(user_id)

        if member_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/chat_send.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        conversation_id = member_stmt:get_value(1)
        clan_name = member_stmt:get_value(2)

        if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
            tx_error = "clans.chat_failed"
            logs:write("error", string.format(
                "[services/clans/chat_send.lua] Некорректный id чата клана. user_id: %d, conversation_id: %s",
                    user_id, tostring(conversation_id)))
            error(tx_error)
        end

        sender_name = user_get_key(user_id, "username")

        if type(sender_name) ~= "string" or sender_name == "" then
            sender_name = tostring(user_id)
        end

        created_at = os.time()

        local ins_res, ins_err = mail_insert_insert_message(
            conversation_id, user_id, sender_name, "clan", nil, body, nil, mail_settings_expires_at())

        if not ins_res then
            tx_error = "clans.chat_failed"
            logs:write("error", string.format(
                "[services/clans/chat_send.lua] Не удалось вставить сообщение. user_id: %d, conversation_id: %d, код: %s",
                    user_id, conversation_id, tostring(ins_err)))
            error(tx_error)
        end

        message_id = ins_res

        local members_stmt, members_err = sqlite:prepare([[
            SELECT user_id
            FROM conversation_members
            WHERE conversation_id = ? AND user_id != ?
        ]])

        if not members_stmt then
            tx_error = "clans.chat_failed"
            logs:write("error", string.format(
                "[services/clans/chat_send.lua] Не удалось подготовить запрос участников чата. conversation_id: %d, ошибка: %s",
                    conversation_id, tostring(members_err or sqlite:errmsg())))
            error(tx_error)
        end

        members_stmt:bind_values(conversation_id, user_id)

        local member_ids = {}

        for row in members_stmt:nrows() do
            if type(row.user_id) == "number" and row.user_id % 1 == 0 then
                member_ids[#member_ids + 1] = row.user_id
            end
        end

        for i = 1, #member_ids do
            local ok_unread, unread_err = mail_insert_mark_unread(conversation_id, member_ids[i])

            if not ok_unread then
                tx_error = "clans.chat_failed"
                logs:write("error", string.format(
                    "[services/clans/chat_send.lua] Не удалось пометить непрочитанным. conversation_id: %d, user_id: %d, код: %s",
                        conversation_id, member_ids[i], tostring(unread_err)))
                error(tx_error)
            end

            pushes[#pushes + 1] = {
                user_id = member_ids[i],
                payload = {
                    conversation_id = conversation_id,
                    kind = "clan",
                    peer_name = clan_name,
                    id = message_id,
                    sender_id = user_id,
                    from_name = sender_name,
                    message_kind = "clan",
                    subject = nil,
                    body = body,
                    data = nil,
                    created_at = created_at
                }
            }
        end
    end

    local ok, tx_err = transaction("services/clans/chat_send.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/chat_send.lua] Сообщение не отправлено. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.chat_failed"
    end

    for i = 1, #pushes do
        mail_insert_push_mail_new(pushes[i].user_id, pushes[i].payload)
    end

    logs:write("info", string.format(
        "[services/clans/chat_send.lua] Сообщение в чат клана отправлено. user_id: %d, conversation_id: %d, message_id: %d, длина: %d",
            user_id, conversation_id, message_id, #body))

    quest_progress_add(user_id, "clan_chat", 1)

    return {
        conversation_id = conversation_id,
        message_id = message_id,
        created_at = created_at
    }
end

return chat_send