-- game/services/user/admin/online/unregister.lua
local state = require("services.user.admin.online.state")

local unregister = function (ws)
    if not state.sessions[ws] then
        return
    end

    state.sessions[ws] = nil

    local connections = state.by_user[ws.user_id]
    if connections then
        for i = #connections, 1, -1 do
            if connections[i] == ws then
                table.remove(connections, i)
                break
            end
        end

        if #connections == 0 then
            state.by_user[ws.user_id] = nil
            state.users_count = state.users_count - 1
        end
    end

    state.online_count = state.online_count - 1
end

return unregister