-- game/services/mail/conversations/is_member.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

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
            "[services/mail/conversations/is_member.lua] Не удалось подготовить запрос проверки членства. ошибка: %s",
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
            "[services/mail/conversations/is_member.lua] Ошибка проверки членства. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return false
    end
end

return is_member