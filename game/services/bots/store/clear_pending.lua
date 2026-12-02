-- game/services/bots/store/clear_pending.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local clear_pending = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/clear_pending.lua] Некорректный id бота при очистке этапа. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM bot_state WHERE bot_id = ?", bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/clear_pending.lua] Не удалось очистить этап бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.pending_clear_failed"
    end

    return true
end

return clear_pending