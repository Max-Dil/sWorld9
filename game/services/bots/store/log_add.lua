-- game/services/bots/store/log_add.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local log_add = function (bot_id, tick_at, stage, level, text)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/log_add.lua] Некорректный id бота при записи лога. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if tick_at ~= nil and (type(tick_at) ~= "number" or tick_at % 1 ~= 0) then
        logs:write("warning",
            string.format("[services/bots/store/log_add.lua] Некорректный tick_at при записи лога. Bot_ID: %d, Tick_At: %s",
                bot_id, tostring(tick_at)))
        return nil, "bots.tick_invalid"
    end

    if stage ~= nil and type(stage) ~= "string" and type(stage) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/store/log_add.lua] Некорректный stage при записи лога. Bot_ID: %d, Тип: %s",
                bot_id, type(stage)))
        return nil, "bots.stage_invalid"
    end

    if level ~= nil and type(level) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/store/log_add.lua] Некорректный level при записи лога. Bot_ID: %d, Тип: %s",
                bot_id, type(level)))
        return nil, "bots.log_level_invalid"
    end

    if type(text) ~= "string" or text == "" then
        logs:write("warning",
            string.format("[services/bots/store/log_add.lua] Некорректный текст лога бота. Bot_ID: %d, Тип: %s",
                bot_id, type(text)))
        return nil, "bots.log_text_invalid"
    end

    if #text > store_constants.max_log_text_length then
        text = text:sub(1, store_constants.max_log_text_length) .. "...(обрезано)"
    end

    local res, err = sqlite:execute([[
        INSERT INTO bot_logs (bot_id, tick_at, stage, level, text, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
    ]], bot_id, tick_at, stage, level, text, os.time())

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/log_add.lua] Не удалось записать лог бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.log_add_failed"
    end

    return true
end

return log_add