-- game/services/user/energy.lua
local pay = require("services.user.pay")

local energy = function (user_id, amount)
    return pay(user_id, nil, amount)
end

return energy