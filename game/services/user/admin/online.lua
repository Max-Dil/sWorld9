-- game/services/user/admin/online.lua
local logs = require("luhtp.logs")

local sessions = {}
local by_user = {}
local online_count = 0
local users_count = 0

local is_valid_id = function (user_id)
    return type(user_id) == "number" and user_id % 1 == 0
end

local register = function (ws, username)
    if sessions[ws] then
        return
    end

    local user_id = ws.user_id

    if not is_valid_id(user_id) then
        logs:write("error", string.format(
            "[services/user/admin/online.lua] Регистрация соединения без валидного user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return
    end

    if type(username) ~= "string" or username == "" then
        username = nil
    end

    sessions[ws] = true

    local connections = by_user[user_id]
    if not connections then
        connections = {}
        by_user[user_id] = connections
        users_count = users_count + 1
    end
    connections[#connections + 1] = ws

    ws.username = username
    ws.username_lower = username and username:lower() or nil
    ws.online_since = os.time()

    online_count = online_count + 1
end

local unregister = function (ws)
    if not sessions[ws] then
        return
    end

    sessions[ws] = nil

    local connections = by_user[ws.user_id]
    if connections then
        for i = #connections, 1, -1 do
            if connections[i] == ws then
                table.remove(connections, i)
                break
            end
        end

        if #connections == 0 then
            by_user[ws.user_id] = nil
            users_count = users_count - 1
        end
    end

    online_count = online_count - 1
end

local set_user = function (ws, user_id, username)
    if not sessions[ws] then
        logs:write("warning",
            "[services/user/admin/online.lua] Попытка смены игрока у неактивного соединения.")
        return nil, "admin.not_online"
    end

    if not is_valid_id(user_id) then
        logs:write("warning", string.format(
            "[services/user/admin/online.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local old_user_id = ws.user_id

    if old_user_id == user_id then
        return true
    end

    local old_connections = by_user[old_user_id]
    if old_connections then
        for i = #old_connections, 1, -1 do
            if old_connections[i] == ws then
                table.remove(old_connections, i)
                break
            end
        end

        if #old_connections == 0 then
            by_user[old_user_id] = nil
            users_count = users_count - 1
        end
    end

    local connections = by_user[user_id]
    if not connections then
        connections = {}
        by_user[user_id] = connections
        users_count = users_count + 1
    end
    connections[#connections + 1] = ws

    ws.user_id = user_id

    if type(username) ~= "string" or username == "" then
        username = nil
    end

    ws.username = username
    ws.username_lower = username and username:lower() or nil

    logs:write("info", string.format(
        "[services/user/admin/online.lua] Соединение переведено на другого игрока. старый user_id: %d, новый user_id: %d",
            old_user_id, user_id))

    return true
end

local get_connections = function (user_id)
    if not is_valid_id(user_id) then
        logs:write("warning", string.format(
            "[services/user/admin/online.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    return by_user[user_id]
end

local get_sessions = function ()
    return sessions
end

local count = function ()
    return online_count
end

local count_users = function ()
    return users_count
end

local exports = {}

exports.register = register
exports.unregister = unregister
exports.set_user = set_user
exports.get_connections = get_connections
exports.get_sessions = get_sessions
exports.count = count
exports.count_users = count_users

return exports