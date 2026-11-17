-- game/services/mail/conversations.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local find_direct = function (user_a, user_b)
    local stmt, err = sqlite:prepare([[
        SELECT cm.conversation_id
        FROM conversation_members cm
        JOIN conversations c ON c.id = cm.conversation_id
        WHERE c.kind = 'direct' AND cm.user_id IN (?, ?)
        GROUP BY cm.conversation_id
        HAVING COUNT(*) = 2
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Не удалось подготовить запрос поиска диалога. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.find_failed"
    end

    stmt:bind_values(user_a, user_b)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil
    else
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Ошибка поиска диалога. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.find_failed"
    end
end

local find_system = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT cm.conversation_id
        FROM conversation_members cm
        JOIN conversations c ON c.id = cm.conversation_id
        WHERE c.kind = 'system' AND cm.user_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Не удалось подготовить запрос поиска системного диалога. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.find_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil
    else
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Ошибка поиска системного диалога. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.find_failed"
    end
end

local create_conversation = function (kind, member_ids)
    local res, err = sqlite:execute(
        "INSERT INTO conversations (kind, created_at) VALUES (?, ?)",
        kind, os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Не удалось создать диалог. kind: %s, код: %s, ошибка: %s",
                tostring(kind), tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "mail.create_failed"
    end

    local conversation_id = sqlite.db:last_insert_rowid()

    if type(conversation_id) ~= "number" then
        logs:write("error",
            "[services/mail/conversations.lua] Не удалось получить id созданного диалога")
        return nil, "mail.create_failed"
    end

    for i = 1, #member_ids do
        local mres, merr = sqlite:execute(
            "INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?)",
            conversation_id, member_ids[i])

        if mres ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/mail/conversations.lua] Не удалось добавить участника диалога. conversation_id: %d, user_id: %d, код: %s, ошибка: %s",
                    conversation_id, member_ids[i], tostring(mres), tostring(merr or sqlite:errmsg())))
            return nil, "mail.create_failed"
        end
    end

    return conversation_id
end

local get_or_create_direct = function (user_a, user_b)
    if type(user_a) ~= "number" or user_a % 1 ~= 0 or type(user_b) ~= "number" or user_b % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/conversations.lua] Некорректные id участников диалога. user_a: %s, user_b: %s",
                tostring(user_a), tostring(user_b)))
        return nil, "mail.peer_invalid"
    end

    if user_a == user_b then
        logs:write("warning", string.format(
            "[services/mail/conversations.lua] Попытка создать диалог с самим собой. user_id: %d",
                user_a))
        return nil, "mail.self_send"
    end

    local low = user_a < user_b and user_a or user_b
    local high = user_a < user_b and user_b or user_a

    local conversation_id, err = find_direct(low, high)

    if conversation_id then
        return conversation_id
    end

    if err then
        return nil, err
    end

    conversation_id = create_conversation("direct", { low, high })

    if not conversation_id then
        return nil, "mail.create_failed"
    end

    return conversation_id
end

local get_or_create_system = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/conversations.lua] Некорректный id игрока для системного диалога. user_id: %s",
                tostring(user_id)))
        return nil, "mail.peer_invalid"
    end

    local conversation_id, err = find_system(user_id)

    if conversation_id then
        return conversation_id
    end

    if err then
        return nil, err
    end

    conversation_id = create_conversation("system", { user_id })

    if not conversation_id then
        return nil, "mail.create_failed"
    end

    return conversation_id
end

local is_member = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        return false
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM conversation_members
        WHERE conversation_id = ? AND user_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Не удалось подготовить запрос проверки членства. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return false
    end

    stmt:bind_values(conversation_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[services/mail/conversations.lua] Ошибка проверки членства. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return false
    end
end

local exports = {}

exports.get_or_create_direct = get_or_create_direct
exports.get_or_create_system = get_or_create_system
exports.is_member = is_member

return exports