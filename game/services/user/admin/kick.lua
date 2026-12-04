-- game/services/user/admin/kick.lua
local logs = require("luhtp.logs")
local online_get_connections = require("services.user.admin.online.get_connections")

local kick = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/kick.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local connections, conn_err = online_get_connections(user_id)

    if conn_err then
        logs:write("warning", string.format(
            "[services/user/admin/kick.lua] Не удалось получить соединения игрока. user_id: %d, ошибка: %s",
                user_id, tostring(conn_err)))
        return nil, conn_err
    end

    if not connections or #connections == 0 then
        logs:write("warning", string.format(
            "[services/user/admin/kick.lua] Игрок не в сети, выкидывание невозможно. user_id: %d",
                user_id))
        return nil, "admin.user_not_online"
    end

    local total = #connections

    for i = total, 1, -1 do
        connections[i]:__close_handler(4004, "admin_kick")
    end

    logs:write("info", string.format(
        "[services/user/admin/kick.lua] Игрок выкинут в main сервис. user_id: %d, соединений: %d",
            user_id, total))

    return true
end

return kick