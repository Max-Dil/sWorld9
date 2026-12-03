-- game/services/ai/active/get.lua
local active = require("services.ai.active.active")

local get = function (user_id)
    if type(user_id) ~= "number" then
        return nil
    end

    return active[user_id]
end

return get
