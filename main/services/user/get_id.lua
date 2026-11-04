-- main/services/user/get_id.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local get_id = function (username)
    if type(username) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/get_id.lua] Никнейм не является строкой. username: %s, тип: %s",
                tostring(username), type(username)))
        return nil, "Никнейм не является строкой"
    end

    username = username:gsub("^%s*(.-)%s*$", "%1")

    if username:len() == 0 then
        logs:write("warning",
            "[services/user/get_id.lua] Пустой никнейм после обрезки пробелов")
        return nil, "Никнейм не может быть пустым"
    end

    local row, err, state = postgres:query_one([[
        SELECT id FROM users WHERE username = $1
    ]], username)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/user/get_id.lua] Ошибка запроса пользователя. username: %s, error: %s, sqlstate: %s",
                    username, tostring(err), tostring(state)))
            return nil, "Не удалось получить пользователя"
        end

        logs:write("warning", string.format(
            "[services/user/get_id.lua] Пользователь не найден. username: %s",
                username))
        return nil, "Пользователь не найден"
    end

    logs:write("info", string.format(
        "[services/user/get_id.lua] Пользователь найден. id: %d, username: %s",
            row.id, username))

    return row.id
end

return get_id