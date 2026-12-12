-- game/services/user/admin/online/list_ids.lua
local state = require("services.user.admin.online.state")

local list_ids = function ()
    local ids = {}

    for user_id in pairs(state.by_user) do
        if type(user_id) == "number" and user_id % 1 == 0 and user_id ~= 0 then
            ids[#ids + 1] = user_id
        end
    end

    return ids
end

return list_ids