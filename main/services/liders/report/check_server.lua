-- main/services/liders/report/check_server.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local check_server = function (server_id)
    local row, err, state = postgres:query_one(
        "SELECT id FROM servers WHERE id = $1", server_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/liders/report/check_server.lua] Ошибка запроса сервера. server_id: %d, error: %s, sqlstate: %s",
                    server_id, tostring(err), tostring(state)))
            return "server.get_failed"
        end

        logs:write("warning",
            string.format("[main/services/liders/report/check_server.lua] Сервер не найден. server_id: %d",
                server_id))
        return "liders.server_not_found"
    end

    return nil
end

return check_server