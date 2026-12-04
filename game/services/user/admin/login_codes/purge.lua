-- game/services/user/admin/login_codes/purge.lua
local state = require("services.user.admin.login_codes.state")

local purge = function (now)
    for code, record in pairs(state.codes) do
        if record.expires <= now then
            state.codes[code] = nil
        end
    end
end

return purge