-- game/services/bots/store/get.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/get.lua] Некорректный id бота. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT * FROM bots WHERE id = ?")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/get.lua] Не удалось подготовить запрос бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(bot_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_named_values()
    elseif res == sqlite.DONE then
        return nil, "bots.not_found"
    else
        logs:write("error",
            string.format("[services/bots/store/get.lua] Ошибка чтения бота. Bot_ID: %d, Код: %s, Ошибка: %s",
                bot_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return get