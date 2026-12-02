-- game/services/bots/store/delete.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local delete = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/delete.lua] Некорректный id бота при удалении. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM bots WHERE id = ?", bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/delete.lua] Не удалось удалить бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.delete_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning",
            string.format("[services/bots/store/delete.lua] Бот для удаления не найден. Bot_ID: %d",
                bot_id))
        return nil, "bots.not_found"
    end

    local logs_res, logs_err = sqlite:execute("DELETE FROM bot_logs WHERE bot_id = ?", bot_id)

    if logs_res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/delete.lua] Не удалось удалить логи бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(logs_err or sqlite:errmsg())))
    end

    local state_res, state_err = sqlite:execute("DELETE FROM bot_state WHERE bot_id = ?", bot_id)

    if state_res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/delete.lua] Не удалось удалить состояние бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(state_err or sqlite:errmsg())))
    end

    logs:write("info",
        string.format("[services/bots/store/delete.lua] Удален бот. Bot_ID: %d",
            bot_id))

    return true
end

return delete