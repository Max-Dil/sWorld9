-- game/services/bots/good/good_stone.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_stone = function (user_id, action)
    return good_grant_resource(user_id, action, "stone", "good_stone")
end

return good_stone