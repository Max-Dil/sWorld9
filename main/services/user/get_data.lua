-- main/services/user/get_data.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local get_data = function (user_id)
    if type(user_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/get_data.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    local row, err, state = postgres:query_one([[
        SELECT id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
        FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/user/get_data.lua] Ошибка запроса пользователя. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "Не удалось получить пользователя"
        end

        logs:write("warning", string.format(
            "[services/user/get_data.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "Пользователь не найден"
    end

    logs:write("info", string.format(
        "[services/user/get_data.lua] Данные пользователя получены. user_id: %d, username: %s",
            user_id, tostring(row.username)))

    return row
end

return get_data
