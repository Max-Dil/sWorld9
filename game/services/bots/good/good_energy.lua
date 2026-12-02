-- game/services/bots/good/good_energy.lua
local good_grant_resource = require("services.bots.good.grant_resource")

local good_energy = function (user_id, action)
    return good_grant_resource(user_id, action, "energy", "good_energy")
end

return good_energy