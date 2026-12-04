-- game/services/mail/delete.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local conversations_is_member = require("services.mail.conversations.is_member")
local push_messages = require("rest.ws.modules.messages")
local ai_active_get = require("services.ai.active.get")

local get_kind = function (conversation_id)
    local stmt, err = sqlite:prepare(
        "SELECT kind FROM conversations WHERE id = ? LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/delete.lua] Не удалось подготовить запрос диалога. conversation_id: %s, ошибка: %s",
                tostring(conversation_id), tostring(err or sqlite:errmsg())))
        return nil, "mail.delete_failed"
    end

    stmt:bind_values(conversation_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil, "mail.conversation_invalid"
    else
        logs:write("error", string.format(
            "[services/mail/delete.lua] Ошибка чтения диалога. conversation_id: %s, код: %s, ошибка: %s",
                tostring(conversation_id), tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.delete_failed"
    end
end

local load_recipients = function (conversation_id, except_user_id)
    local recipients = {}

    local stmt, err = sqlite:prepare([[
        SELECT user_id
        FROM conversation_members
        WHERE conversation_id = ? AND user_id != ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/delete.lua] Не удалось подготовить запрос участников. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return recipients
    end

    stmt:bind_values(conversation_id, except_user_id)

    for row in stmt:nrows() do
        recipients[#recipients + 1] = row.user_id
    end

    return recipients
end

local delete = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/delete.lua] Некорректные параметры. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "mail.delete_failed"
    end

    local kind, kind_err = get_kind(conversation_id)

    if not kind then
        return nil, kind_err
    end

    if not conversations_is_member(user_id, conversation_id) then
        logs:write("warning", string.format(
            "[services/mail/delete.lua] Игрок не является участником диалога. user_id: %d, conversation_id: %d",
                user_id, conversation_id))
        return nil, "mail.conversation_invalid"
    end

    local tx_error
    local is_clan = kind == "clan"

    local tx_callback = function ()
        if is_clan then
            local rstmt, rerr = sqlite:prepare([[
                SELECT cm.role
                FROM clan_members cm
                JOIN clans c ON c.id = cm.clan_id
                WHERE c.chat_conversation_id = ? AND cm.user_id = ? AND cm.role != 'ex'
                LIMIT 1
            ]])

            if not rstmt then
                tx_error = "mail.delete_failed"
                error(tx_error)
            end

            rstmt:bind_values(conversation_id, user_id)

            if not (rstmt:step() == sqlite.ROW and (rstmt:get_value(0) == "leader" or rstmt:get_value(0) == "deputy")) then
                tx_error = "mail.delete_forbidden"
                error(tx_error)
            end

            local dres, derr = sqlite:execute(
                "DELETE FROM messages WHERE conversation_id = ?",
                conversation_id)

            if dres ~= sqlite.DONE then
                tx_error = "mail.delete_failed"
                logs:write("error", string.format(
                    "[services/mail/delete.lua] Не удалось очистить чат клана. user_id: %d, conversation_id: %d, ошибка: %s",
                        user_id, conversation_id, tostring(derr or sqlite:errmsg())))
                error(tx_error)
            end

            return
        end

        local mres, merr = sqlite:execute(
            "DELETE FROM messages WHERE conversation_id = ?",
            conversation_id)

        if mres ~= sqlite.DONE then
            tx_error = "mail.delete_failed"
            logs:write("error", string.format(
                "[services/mail/delete.lua] Не удалось удалить сообщения. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conversation_id, tostring(merr or sqlite:errmsg())))
            error(tx_error)
        end

        if kind == "ai" then
            local ares, aerr = sqlite:execute(
                "DELETE FROM ai_conversations WHERE conversation_id = ?",
                conversation_id)

            if ares ~= sqlite.DONE then
                tx_error = "mail.delete_failed"
                logs:write("error", string.format(
                    "[services/mail/delete.lua] Не удалось удалить ИИ-диалог. user_id: %d, conversation_id: %d, ошибка: %s",
                        user_id, conversation_id, tostring(aerr or sqlite:errmsg())))
                error(tx_error)
            end
        end

        local cres, cerr = sqlite:execute(
            "DELETE FROM conversation_members WHERE conversation_id = ?",
            conversation_id)

        if cres ~= sqlite.DONE then
            tx_error = "mail.delete_failed"
            logs:write("error", string.format(
                "[services/mail/delete.lua] Не удалось удалить участников. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conversation_id, tostring(cerr or sqlite:errmsg())))
            error(tx_error)
        end

        local fres, ferr = sqlite:execute(
            "DELETE FROM conversations WHERE id = ?",
            conversation_id)

        if fres ~= sqlite.DONE then
            tx_error = "mail.delete_failed"
            logs:write("error", string.format(
                "[services/mail/delete.lua] Не удалось удалить диалог. user_id: %d, conversation_id: %d, ошибка: %s",
                    user_id, conversation_id, tostring(ferr or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/mail/delete.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/mail/delete.lua] Ошибка удаления чата. user_id: %d, conversation_id: %d, kind: %s, ошибка: %s",
                user_id, conversation_id, tostring(kind), tostring(tx_error or err)))
        return nil, tx_error or "mail.delete_failed"
    end

    if kind == "ai" then
        local req = ai_active_get(user_id)

        if req and req.conversation_id == conversation_id then
            req.cancelled = true
        end
    end

    local recipients = load_recipients(conversation_id, user_id)

    for i = 1, #recipients do
        push_messages.send(recipients[i], {
            type = "mail_deleted",
            data = {
                conversation_id = conversation_id,
                cleared = is_clan or nil
            }
        })
    end

    if is_clan then
        push_messages.send(user_id, {
            type = "mail_deleted",
            data = {
                conversation_id = conversation_id,
                cleared = true
            }
        })
    end

    logs:write("info", string.format(
        "[services/mail/delete.lua] Чат удален. user_id: %d, conversation_id: %d, kind: %s",
            user_id, conversation_id, tostring(kind)))

    return true
end

return delete