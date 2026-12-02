-- game/services/bots/good/good_coins.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_coins = function (user_id, action)
    return good_grant_resource(user_id, action, "money", "good_coins")
end

return good_coins