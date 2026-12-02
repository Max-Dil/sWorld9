-- game/services/bots/store/set_run_result.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local set_run_result = function (bot_id, last_turn, status, error_text)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/set_run_result.lua] Некорректный id бота при сохранении тика. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if last_turn ~= nil and type(last_turn) ~= "number" and type(last_turn) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/store/set_run_result.lua] Некорректное значение last_turn. Bot_ID: %d, Тип: %s",
                bot_id, type(last_turn)))
        return nil, "bots.last_turn_invalid"
    end

    if status ~= nil and (type(status) ~= "string" or #status > store_constants.max_status_length) then
        logs:write("warning",
            string.format("[services/bots/store/set_run_result.lua] Некорректный статус тика бота. Bot_ID: %d, Status: %s",
                bot_id, tostring(status)))
        return nil, "bots.status_invalid"
    end

    if error_text ~= nil and type(error_text) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/store/set_run_result.lua] Некорректный текст ошибки тика бота. Bot_ID: %d, Тип: %s",
                bot_id, type(error_text)))
        return nil, "bots.error_text_invalid"
    end

    local res, err = sqlite:execute([[
        UPDATE bots SET last_turn = ?, last_tick_at = ?, last_status = ?, last_error = ?
        WHERE id = ?
    ]], last_turn, os.time(), status, error_text, bot_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/set_run_result.lua] Не удалось сохранить результат тика. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.run_result_failed"
    end

    return true
end

return set_run_result