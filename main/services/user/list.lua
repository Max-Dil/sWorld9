-- main/services/user/list.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local list = function ()
    local rows, err, state = postgres:query([[
        SELECT id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
        FROM users
        ORDER BY id ASC
    ]])

    if not rows then
        logs:write("error", string.format(
            "[services/user/list.lua] Ошибка запроса списка пользователей. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "Не удалось получить список пользователей"
    end

    logs:write("info", string.format(
        "[services/user/list.lua] Список пользователей получен. количество: %d",
            #rows))

    return rows
end

return list
