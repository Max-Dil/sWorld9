-- game/services/bots/store/save_pending.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local save_pending = function (bot_id, tick_at, next_stage, data)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/save_pending.lua] Некорректный id бота при сохранении этапа. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(tick_at) ~= "number" or tick_at % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/store/save_pending.lua] Некорректный tick_at этапа бота. Bot_ID: %d, Tick_At: %s",
                bot_id, tostring(tick_at)))
        return nil, "bots.tick_invalid"
    end

    if type(next_stage) ~= "number" or next_stage % 1 ~= 0
        or next_stage < store_constants.min_stage or next_stage > store_constants.max_stage then
        logs:write("warning",
            string.format("[services/bots/store/save_pending.lua] Некорректный номер этапа бота. Bot_ID: %d, Next_Stage: %s",
                bot_id, tostring(next_stage)))
        return nil, "bots.stage_invalid"
    end

    if type(data) ~= "string" or data == "" or #data > store_constants.max_pending_length then
        logs:write("warning",
            string.format("[services/bots/store/save_pending.lua] Некорректные данные этапа бота. Bot_ID: %d, Тип: %s",
                bot_id, type(data)))
        return nil, "bots.pending_invalid"
    end

    local res, err = sqlite:execute([[
        INSERT OR REPLACE INTO bot_state (bot_id, tick_at, next_stage, data, created_at)
        VALUES (?, ?, ?, ?, ?)
    ]], bot_id, tick_at, next_stage, data, os.time())

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/save_pending.lua] Не удалось сохранить этап бота. Bot_ID: %d, Этап: %d, Ошибка: %s",
                bot_id, next_stage, tostring(err or sqlite:errmsg())))
        return nil, "bots.pending_save_failed"
    end

    return true
end

return save_pending