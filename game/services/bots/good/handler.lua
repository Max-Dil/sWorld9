-- game/services/bots/good/handler.lua
local logs = require("luhtp.logs")
local good_actions = require("services.bots.good.actions")

local handler = function (act)
    if type(act) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/good/handler.lua] Некорректный идентификатор действия. act: %s, тип: %s",
                tostring(act), type(act)))
        return nil, "bots.action_invalid"
    end

    return good_actions[act]
end

return handler