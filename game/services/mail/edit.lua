-- game/services/mail/edit.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local conversations_is_member = require("services.mail.conversations.is_member")
local push_messages = require("rest.ws.modules.messages")
local ai_edit = require("services.ai.edit")

local load_message = function (message_id)
    local stmt, err = sqlite:prepare([[
        SELECT id, conversation_id, sender_id, kind, data
        FROM messages
        WHERE id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/edit.lua] Не удалось подготовить запрос сообщения. message_id: %s, ошибка: %s",
                tostring(message_id), tostring(err or sqlite:errmsg())))
        return nil, "mail.edit_failed"
    end

    stmt:bind_values(message_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            id = stmt:get_value(0),
            conversation_id = stmt:get_value(1),
            sender_id = stmt:get_value(2),
            kind = stmt:get_value(3),
            data = stmt:get_value(4)
        }
    elseif res == sqlite.DONE then
        return nil, "mail.message_invalid"
    else
        logs:write("error", string.format(
            "[services/mail/edit.lua] Ошибка чтения сообщения. message_id: %s, код: %s, ошибка: %s",
                tostring(message_id), tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.edit_failed"
    end
end

local get_kind = function (conversation_id)
    local stmt, err = sqlite:prepare(
        "SELECT kind FROM conversations WHERE id = ? LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/edit.lua] Не удалось подготовить запрос диалога. conversation_id: %s, ошибка: %s",
                tostring(conversation_id), tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(conversation_id)

    if stmt:step() == sqlite.ROW then
        return stmt:get_value(0)
    end

    return nil
end

local push_recipients = function (conversation_id, kind, except_user_id)
    local recipients = {}

    if kind == "clan" then
        local stmt, err = sqlite:prepare([[
            SELECT cm.user_id
            FROM clan_members cm
            JOIN clans c ON c.id = cm.clan_id
            WHERE c.chat_conversation_id = ? AND cm.user_id != ? AND cm.role != 'ex'
        ]])

        if not stmt then
            logs:write("error", string.format(
                "[services/mail/edit.lua] Не удалось подготовить запрос участников клана. conversation_id: %d, ошибка: %s",
                    conversation_id, tostring(err or sqlite:errmsg())))
            return recipients
        end

        stmt:bind_values(conversation_id, except_user_id)

        for row in stmt:nrows() do
            recipients[#recipients + 1] = row.user_id
        end

        return recipients
    end

    local stmt, err = sqlite:prepare([[
        SELECT user_id
        FROM conversation_members
        WHERE conversation_id = ? AND user_id != ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/edit.lua] Не удалось подготовить запрос участников. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return recipients
    end

    stmt:bind_values(conversation_id, except_user_id)

    for row in stmt:nrows() do
        recipients[#recipients + 1] = row.user_id
    end

    return recipients
end

local edit = function (user_id, message_id, body, ip)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(message_id) ~= "number" or message_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Некорректные параметры. user_id: %s, message_id: %s",
                tostring(user_id), tostring(message_id)))
        return nil, "mail.edit_failed"
    end

    if type(body) ~= "string" or body == "" then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(body)))
        return nil, "mail.body_invalid"
    end

    if #body > 1000 then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Сообщение слишком длинное. user_id: %d, размер: %d",
                user_id, #body))
        return nil, "mail.body_invalid"
    end

    local message, msg_err = load_message(message_id)

    if not message then
        return nil, msg_err
    end

    local kind = get_kind(message.conversation_id)

    if kind == "ai" then
        return ai_edit(user_id, message.conversation_id, message_id, body, ip)
    end

    if message.kind ~= "message" and message.kind ~= "clan" then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Этот тип сообщения редактировать нельзя. user_id: %d, kind: %s",
                user_id, tostring(message.kind)))
        return nil, "mail.message_invalid"
    end

    if message.sender_id ~= user_id then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Редактировать можно только свои сообщения. user_id: %d, message_id: %d",
                user_id, message_id))
        return nil, "mail.message_invalid"
    end

    if not conversations_is_member(user_id, message.conversation_id) then
        logs:write("warning", string.format(
            "[services/mail/edit.lua] Игрок не является участником диалога. user_id: %d, conversation_id: %d",
                user_id, message.conversation_id))
        return nil, "mail.message_invalid"
    end

    local ok_data, data_json = pcall(cjson.encode, { edited = true })

    if not ok_data then
        data_json = nil
    end

    local tx_error

    local tx_callback = function ()
        local res, err = sqlite:execute(
            "UPDATE messages SET body = ?, data = ? WHERE id = ? AND conversation_id = ?",
            body, data_json, message_id, message.conversation_id)

        if res ~= sqlite.DONE then
            tx_error = "mail.edit_failed"
            logs:write("error", string.format(
                "[services/mail/edit.lua] Не удалось обновить сообщение. user_id: %d, message_id: %d, ошибка: %s",
                    user_id, message_id, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/mail/edit.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/mail/edit.lua] Ошибка редактирования. user_id: %d, message_id: %d, ошибка: %s",
                user_id, message_id, tostring(tx_error or err)))
        return nil, tx_error or "mail.edit_failed"
    end

    local recipients = push_recipients(message.conversation_id, kind, user_id)

    for i = 1, #recipients do
        push_messages.send(recipients[i], {
            type = "mail_edited",
            data = {
                conversation_id = message.conversation_id,
                message_id = message_id,
                body = body
            }
        })
    end

    logs:write("info", string.format(
        "[services/mail/edit.lua] Сообщение отредактировано. user_id: %d, message_id: %d, conversation_id: %d",
            user_id, message_id, message.conversation_id))

    return message.conversation_id, message_id
end

return edit