-- game/services/user/admin/online/set_user.lua
local logs = require("luhtp.logs")
local state = require("services.user.admin.online.state")
local is_valid_id = require("services.user.admin.online.is_valid_id")

local set_user = function (ws, user_id, username)
    if not state.sessions[ws] then
        logs:write("warning",
            string.format("[services/user/admin/online/set_user.lua] Попытка смены игрока у неактивного соединения."))
        return nil, "admin.not_online"
    end

    if not is_valid_id(user_id) then
        logs:write("warning", string.format(
            "[services/user/admin/online/set_user.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local old_user_id = ws.user_id

    if old_user_id == user_id then
        return true
    end

    local old_connections = state.by_user[old_user_id]
    if old_connections then
        for i = #old_connections, 1, -1 do
            if old_connections[i] == ws then
                table.remove(old_connections, i)
                break
            end
        end

        if #old_connections == 0 then
            state.by_user[old_user_id] = nil
            state.users_count = state.users_count - 1
        end
    end

    local connections = state.by_user[user_id]
    if not connections then
        connections = {}
        state.by_user[user_id] = connections
        state.users_count = state.users_count + 1
    end
    connections[#connections + 1] = ws

    ws.user_id = user_id

    if type(username) ~= "string" or username == "" then
        username = nil
    end

    ws.username = username
    ws.username_lower = username and username:lower() or nil

    logs:write("info", string.format(
        "[services/user/admin/online/set_user.lua] Соединение переведено на другого игрока. старый user_id: %d, новый user_id: %d",
            old_user_id, user_id))

    return true
end

return set_user