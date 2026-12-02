-- game/services/bots/context/mark_read.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local mark_read = function (conversation_id, user_id)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/mark_read.lua] Некорректный id диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "bots.conversation_id_invalid"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/mark_read.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    local ok, err = sqlite:execute([[
        UPDATE conversation_members
        SET unread = 0, last_read_at = ?
        WHERE conversation_id = ? AND user_id = ?
    ]], os.time(), conversation_id, user_id)

    if ok == false or ok == nil or (type(ok) == "number" and sqlite.OK ~= nil and ok ~= sqlite.OK) then
        logs:write("error",
            string.format("[services/bots/context/mark_read.lua] Не удалось отметить диалог прочитанным. Conversation_ID: %d, User_ID: %d, Ошибка: %s",
                conversation_id, user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return true
end

return mark_read