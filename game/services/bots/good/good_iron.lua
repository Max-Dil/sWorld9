-- game/services/bots/good/good_iron.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_iron = function (user_id, action)
    return good_grant_resource(user_id, action, "iron", "good_iron")
end

return good_iron