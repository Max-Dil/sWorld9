-- game/services/bots/store/get_pending.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get_pending = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/get_pending.lua] Некорректный id бота при чтении этапа. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local stmt, err = sqlite:prepare(
        "SELECT tick_at, next_stage, data FROM bot_state WHERE bot_id = ?")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/get_pending.lua] Не удалось подготовить запрос этапа бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(bot_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            tick_at = stmt:get_value(0),
            next_stage = stmt:get_value(1),
            data = stmt:get_value(2)
        }
    elseif res == sqlite.DONE then
        return nil
    else
        logs:write("error",
            string.format("[services/bots/store/get_pending.lua] Ошибка чтения этапа бота. Bot_ID: %d, Код: %s, Ошибка: %s",
                bot_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return get_pending