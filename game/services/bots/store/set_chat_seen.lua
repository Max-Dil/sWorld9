-- game/services/bots/store/set_chat_seen.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local set_chat_seen = function (bot_id, chat_seen_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/set_chat_seen.lua] Некорректный id бота. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(chat_seen_id) ~= "number" or chat_seen_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/store/set_chat_seen.lua] Некорректный chat_seen_id. Bot_ID: %d, Chat_Seen_ID: %s",
                bot_id, tostring(chat_seen_id)))
        return nil, "bots.chat_seen_invalid"
    end

    local res, err = sqlite:execute("UPDATE bots SET chat_seen_id = ? WHERE id = ?", chat_seen_id, bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/set_chat_seen.lua] Не удалось обновить chat_seen_id. Bot_ID: %d, Chat_Seen_ID: %d, Ошибка: %s",
                bot_id, chat_seen_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.chat_seen_failed"
    end

    return true
end

return set_chat_seen