-- main/services/user/get_id.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local get_id = function (username)
    if type(username) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/get_id.lua] Никнейм не является строкой. username: %s, тип: %s",
                tostring(username), type(username)))
        return nil, "user.nickname_not_string"
    end

    username = username:gsub("^%s*(.-)%s*$", "%1")

    if username:len() == 0 then
        logs:write("warning", "[main/services/user/get_id.lua] Пустой никнейм после обрезки пробелов")
        return nil, "user.nickname_empty"
    end

    local row, err, state = postgres:query_one([[
        SELECT id FROM users WHERE username = $1
    ]], username)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/user/get_id.lua] Ошибка запроса пользователя. username: %s, error: %s, sqlstate: %s",
                    username, tostring(err), tostring(state)))
            return nil, "user.get_failed"
        end

        logs:write("warning",
            string.format("[main/services/user/get_id.lua] Пользователь не найден. username: %s",
                username))
        return nil, "user.not_found"
    end

    logs:write("info",
        string.format("[main/services/user/get_id.lua] Пользователь найден. id: %d, username: %s",
            row.id, username))

    return row.id
end

return get_id