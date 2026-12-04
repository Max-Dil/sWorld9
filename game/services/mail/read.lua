-- game/services/mail/read.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local conversations_is_member = require("services.mail.conversations.is_member")

local read = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/read.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "mail.conversation_invalid"
    end

    if not conversations_is_member(user_id, conversation_id) then
        logs:write("warning", string.format(
            "[services/mail/read.lua] Игрок не является участником диалога. user_id: %d, conversation_id: %d",
                user_id, conversation_id))
        return nil, "mail.conversation_invalid"
    end

    local res, err = sqlite:execute([[
        UPDATE conversation_members
        SET unread = 0, last_read_at = ?
        WHERE conversation_id = ? AND user_id = ?
    ]], os.time(), conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/read.lua] Не удалось сбросить непрочитанные. conversation_id: %d, user_id: %d, ошибка: %s",
                conversation_id, user_id, tostring(err or sqlite:errmsg())))
        return nil, "mail.history_failed"
    end

    return conversation_id
end

return read