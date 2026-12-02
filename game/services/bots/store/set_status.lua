-- game/services/bots/store/set_status.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local set_status = function (bot_id, status, error_text)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/set_status.lua] Некорректный id бота при смене статуса. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(status) ~= "string" or status == "" or #status > store_constants.max_status_length then
        logs:write("warning",
            string.format("[services/bots/store/set_status.lua] Некорректный статус бота. Bot_ID: %d, Status: %s",
                bot_id, tostring(status)))
        return nil, "bots.status_invalid"
    end

    if error_text ~= nil and type(error_text) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/store/set_status.lua] Некорректный текст ошибки статуса. Bot_ID: %d, Тип: %s",
                bot_id, type(error_text)))
        return nil, "bots.error_text_invalid"
    end

    local res, err = sqlite:execute(
        "UPDATE bots SET last_status = ?, last_error = ? WHERE id = ?",
        status, error_text, bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/set_status.lua] Не удалось сохранить статус бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.status_failed"
    end

    logs:write("info",
        string.format("[services/bots/store/set_status.lua] Обновлен статус бота. Bot_ID: %d, Status: %s",
            bot_id, status))

    return true
end

return set_status