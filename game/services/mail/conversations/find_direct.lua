-- game/services/mail/conversations/find_direct.lua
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
            "[services/mail/conversations/find_direct.lua] Не удалось подготовить запрос поиска диалога. ошибка: %s",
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
            "[services/mail/conversations/find_direct.lua] Ошибка поиска диалога. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.find_failed"
    end
end

return find_direct