-- game/services/bots/store/set_last_tick.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local set_last_tick = function (bot_id, now)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/set_last_tick.lua] Некорректный id бота. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(now) ~= "number" or now % 1 ~= 0 or now <= 0 then
        logs:write("warning",
            string.format("[services/bots/store/set_last_tick.lua] Некорректное время запуска бота. Bot_ID: %d, Now: %s",
                bot_id, tostring(now)))
        return nil, "bots.tick_invalid"
    end

    local res, err = sqlite:execute([[
        UPDATE bots SET last_tick_at = ?
        WHERE id = ?
    ]], now, bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/set_last_tick.lua] Не удалось сохранить время запуска бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.last_tick_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning",
            string.format("[services/bots/store/set_last_tick.lua] Бот для сохранения времени запуска не найден. Bot_ID: %d",
                bot_id))
        return nil, "bots.not_found"
    end

    return true
end

return set_last_tick