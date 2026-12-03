-- game/services/ai/active/finish.lua
local active = require("services.ai.active.active")

local finish = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return
    end

    active[user_id] = nil
end

return finish
