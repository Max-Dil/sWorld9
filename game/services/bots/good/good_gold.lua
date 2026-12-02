-- game/services/bots/good/good_gold.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_gold = function (user_id, action)
    return good_grant_resource(user_id, action, "gold", "good_gold")
end

return good_gold