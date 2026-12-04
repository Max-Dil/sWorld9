-- game/services/mail/conversations/find_system.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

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
            "[services/mail/conversations/find_system.lua] Не удалось подготовить запрос поиска системного диалога. ошибка: %s",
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
            "[services/mail/conversations/find_system.lua] Ошибка поиска системного диалога. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.find_failed"
    end
end

return find_system