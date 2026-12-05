-- main/services/server/get.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local get = function (server_id)
    if type(server_id) ~= "number" or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("warning",
            string.format("[main/services/server/get.lua] Не валидный server_id. server_id: %s, тип: %s",
                tostring(server_id), type(server_id)))
        return nil, "server.server_id_invalid"
    end

    local row, err, state = postgres:query_one([[
        SELECT id, mode, name, domain, host, port, max_players, is_premium, created_at
        FROM servers WHERE id = $1
    ]], server_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/server/get.lua] Ошибка запроса сервера. server_id: %d, error: %s, sqlstate: %s",
                    server_id, tostring(err), tostring(state)))
            return nil, "server.get_failed"
        end

        logs:write("warning",
            string.format("[main/services/server/get.lua] Сервер не найден. server_id: %d",
                server_id))
        return nil, "server.not_found"
    end

    logs:write("info",
        string.format("[main/services/server/get.lua] Сервер получен. server_id: %d, name: %s, is_premium: %s",
            server_id, tostring(row.name), tostring(row.is_premium)))

    return row
end

return get