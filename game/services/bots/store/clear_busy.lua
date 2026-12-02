-- game/services/bots/store/clear_busy.lua
local logs = require("luhtp.logs")
local store_busy_state = require("services.bots.store.busy_state")

local clear_busy = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/clear_busy.lua] Некорректный id бота при снятии занятости. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    store_busy_state[bot_id] = nil
    return true
end

return clear_busy