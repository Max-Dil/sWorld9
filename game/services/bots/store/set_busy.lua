-- game/services/bots/store/set_busy.lua
local logs = require("luhtp.logs")
local store_busy_state = require("services.bots.store.busy_state")

local set_busy = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/set_busy.lua] Некорректный id бота при установке занятости. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return false, "bots.id_invalid"
    end

    if store_busy_state[bot_id] then
        return false
    end

    store_busy_state[bot_id] = true
    return true
end

return set_busy