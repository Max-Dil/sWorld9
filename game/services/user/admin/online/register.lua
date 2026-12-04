-- game/services/user/admin/online/register.lua
local logs = require("luhtp.logs")
local state = require("services.user.admin.online.state")
local is_valid_id = require("services.user.admin.online.is_valid_id")

local register = function (ws, username)
    if state.sessions[ws] then
        return
    end

    local user_id = ws.user_id

    if not is_valid_id(user_id) then
        logs:write("error", string.format(
            "[services/user/admin/online/register.lua] Регистрация соединения без валидного user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return
    end

    if type(username) ~= "string" or username == "" then
        username = nil
    end

    state.sessions[ws] = true

    local connections = state.by_user[user_id]
    if not connections then
        connections = {}
        state.by_user[user_id] = connections
        state.users_count = state.users_count + 1
    end
    connections[#connections + 1] = ws

    ws.username = username
    ws.username_lower = username and username:lower() or nil
    ws.online_since = os.time()

    state.online_count = state.online_count + 1
end

return register