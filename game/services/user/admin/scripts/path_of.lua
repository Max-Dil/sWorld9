-- game/services/user/admin/scripts/path_of.lua
local constants = require("services.user.admin.scripts.constants")

local path_of = function (id)
    return constants.DIRECTORY .. "/" .. id .. constants.SUFFIX
end

return path_of