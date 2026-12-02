-- game/services/bots/good/user_bot_id.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local user_bot_id = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/user_bot_id.lua] Некорректный user_id для поиска бота. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT id FROM bots WHERE user_id = ?")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/good/user_bot_id.lua] Не удалось подготовить запрос бота по user_id. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local bot_id = stmt:get_value(0)

        if type(bot_id) == "number" and bot_id % 1 == 0 and bot_id > 0 then
            return bot_id
        end

        logs:write("error",
            string.format("[services/bots/good/user_bot_id.lua] Некорректный id бота в базе. user_id: %d, bot_id: %s",
                user_id, tostring(bot_id)))
        return nil, "bots.id_invalid"
    elseif res == sqlite.DONE then
        return nil, "bots.not_found"
    end

    logs:write("error",
        string.format("[services/bots/good/user_bot_id.lua] Ошибка чтения бота по user_id. user_id: %d, код: %s, ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))
    return nil, "common.execute_failed"
end

return user_bot_id