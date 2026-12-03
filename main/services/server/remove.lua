-- main/services/server/remove.lua
local postgres = require("db.postgres.postgres")
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")

local remove = function (server_id)
    if type(server_id) ~= "number" or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("warning",
            string.format("[main/services/server/remove.lua] Не валидный server_id. server_id: %s, тип: %s",
                tostring(server_id), type(server_id)))
        return nil, "server.server_id_invalid"
    end

    local row, err, state = postgres:query_one([[
        DELETE FROM servers WHERE id = $1 RETURNING id
    ]], server_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/server/remove.lua] Не удалось удалить сервер. server_id: %d, error: %s, sqlstate: %s",
                    server_id, tostring(err), tostring(state)))
            return nil, "server.remove_failed"
        end

        logs:write("warning",
            string.format("[main/services/server/remove.lua] Сервер не найден. server_id: %d",
                server_id))
        return nil, "server.not_found"
    end

    local ok, del_err = pcall(redis.command, redis, "DEL", "servers:list")
    if not ok then
        logs:write("error",
            string.format("[main/services/server/remove.lua] Ошибка Redis при очистке кэша. ошибка: %s",
                tostring(del_err)))
    end

    logs:write("info",
        string.format("[main/services/server/remove.lua] Сервер удалён. server_id: %d",
            server_id))

    return true
end

return remove