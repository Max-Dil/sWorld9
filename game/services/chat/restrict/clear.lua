-- game/services/chat/restrict/clear.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local clear = function (user_id, admin_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/clear.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/clear.lua] Некорректный id администратора. user_id: %d, admin_id: %s",
                user_id, tostring(admin_id)))
        return nil, "admin.access_denied"
    end

    local res, err = sqlite:execute("DELETE FROM chat_restrictions WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/chat/restrict/clear.lua] Не удалось снять ограничение. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "chat.restrict_failed"
    end

    logs:write("admin", string.format(
        "[services/chat/restrict/clear.lua] Ограничение чата снято. admin_id: %d, user_id: %d",
            admin_id, user_id))

    return true
end

return clear
