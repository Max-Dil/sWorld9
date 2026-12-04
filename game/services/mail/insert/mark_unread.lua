-- game/services/mail/insert/mark_unread.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local mark_unread = function (conversation_id, user_id)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 or type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return nil, "mail.insert_failed"
    end

    local res, err = sqlite:execute([[
        UPDATE conversation_members
        SET unread = unread + 1
        WHERE conversation_id = ? AND user_id = ?
    ]], conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/insert/mark_unread.lua] Не удалось увеличить счётчик непрочитанных. conversation_id: %d, user_id: %d, ошибка: %s",
                conversation_id, user_id, tostring(err or sqlite:errmsg())))
        return nil, "mail.insert_failed"
    end

    return true
end

return mark_unread