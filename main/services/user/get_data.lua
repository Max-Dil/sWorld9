-- main/services/user/get_data.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local user_constants = require("services.user.constants")

local get_data = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/get_data.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if user_id == 0 then
        logs:write("info", "[main/services/user/get_data.lua] Выдан гостевой профиль без запроса в бд. user_id: 0")
        return {
            id = user_constants.GUEST_USER_ID,
            username = user_constants.GUEST_USERNAME,
            is_premium = false,
            is_admin = false,
            is_guest = true
        }
    end

    local row, err, state = postgres:query_one([[
        SELECT id, username, email, telegram, tg_chat_id,
            (is_premium AND (premium_until IS NULL OR premium_until > now())) AS is_premium,
            EXTRACT(EPOCH FROM premium_until)::BIGINT AS premium_until,
            is_admin, created_at
        FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/user/get_data.lua] Ошибка запроса пользователя. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "user.get_failed"
        end

        logs:write("warning",
            string.format("[main/services/user/get_data.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "user.not_found"
    end

    logs:write("info",
        string.format("[main/services/user/get_data.lua] Данные пользователя получены. user_id: %d, username: %s, is_premium: %s",
            user_id, tostring(row.username), tostring(row.is_premium)))

    return row
end

return get_data