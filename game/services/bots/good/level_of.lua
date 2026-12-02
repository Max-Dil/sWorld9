-- game/services/bots/good/level_of.lua
local logs = require("luhtp.logs")

local level_of = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id <= 0 then
        logs:write("warning",
            string.format("[services/bots/good/level_of.lua] Некорректный id бота. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    return "bot_" .. tostring(bot_id)
end

return level_of