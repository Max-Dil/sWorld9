-- game/services/telegram/send_to_user.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local send = require("services.telegram.send")

local send_to_user = function (user_id, text)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning",
            string.format("[services/telegram/send_to_user.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local row, err = user_get_key(user_id, "tg_chat_id, is_bot", true)

    if not row then
        logs:write("error",
            string.format("[services/telegram/send_to_user.lua] Не удалось получить данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "user.not_found"
    end

    if row[2] == 1 then
        return false
    end

    local chat_id = row[1]

    if type(chat_id) ~= "number" or chat_id % 1 ~= 0 or chat_id == 0 then
        return false
    end

    return send(chat_id, text)
end

return send_to_user