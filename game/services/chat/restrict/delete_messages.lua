-- game/services/chat/restrict/delete_messages.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local delete_messages = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/delete_messages.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM chat_messages WHERE sender_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/chat/restrict/delete_messages.lua] Не удалось удалить сообщения. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "chat.restrict_failed"
    end

    local deleted = sqlite:changes()

    logs:write("info", string.format(
        "[services/chat/restrict/delete_messages.lua] Сообщения игрока удалены из чата. user_id: %d, удалено: %d",
            user_id, deleted))

    return deleted
end

return delete_messages
