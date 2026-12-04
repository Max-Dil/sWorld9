-- game/services/mail/conversations/create_conversation.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local create_conversation = function (kind, member_ids)
    local res, err = sqlite:execute(
        "INSERT INTO conversations (kind, created_at) VALUES (?, ?)",
        kind, os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/conversations/create_conversation.lua] Не удалось создать диалог. kind: %s, код: %s, ошибка: %s",
                tostring(kind), tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "mail.create_failed"
    end

    local conversation_id = sqlite.db:last_insert_rowid()

    if type(conversation_id) ~= "number" then
        logs:write("error",
            string.format("[services/mail/conversations/create_conversation.lua] Не удалось получить id созданного диалога"))
        return nil, "mail.create_failed"
    end

    for i = 1, #member_ids do
        local mres, merr = sqlite:execute(
            "INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?)",
            conversation_id, member_ids[i])

        if mres ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/mail/conversations/create_conversation.lua] Не удалось добавить участника диалога. conversation_id: %d, user_id: %d, код: %s, ошибка: %s",
                    conversation_id, member_ids[i], tostring(mres), tostring(merr or sqlite:errmsg())))
            return nil, "mail.create_failed"
        end
    end

    return conversation_id
end

return create_conversation