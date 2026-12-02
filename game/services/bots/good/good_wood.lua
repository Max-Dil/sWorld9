-- game/services/bots/good/good_wood.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_wood = function (user_id, action)
    return good_grant_resource(user_id, action, "wood", "good_wood")
end

return good_wood