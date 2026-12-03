-- main/services/user/set_email.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local set_email = function (user_id, email)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[main/services/user/set_email.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if type(email) ~= "string" or email == "" or #email > 254 then
        logs:write("warning",
            string.format("[main/services/user/set_email.lua] Некорректная почта. user_id: %d",
                user_id))
        return nil, "user.email_invalid"
    end

    local row, err, state = postgres:query_one([[
        UPDATE users
        SET email = $2
        WHERE id = $1
        RETURNING id, username, email
    ]], user_id, email)

    if not row then
        if tostring(state) == "23505" then
            logs:write("warning",
                string.format("[main/services/user/set_email.lua] Почта уже привязана к другому аккаунту. user_id: %d",
                    user_id))
            return nil, "user.email_taken"
        end

        if err or state then
            logs:write("error",
                string.format("[main/services/user/set_email.lua] Ошибка обновления почты. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "user.email_update_failed"
        end

        logs:write("warning",
            string.format("[main/services/user/set_email.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "user.not_found"
    end

    logs:write("info",
        string.format("[main/services/user/set_email.lua] Почта привязана. user_id: %d",
            user_id))

    return row
end

return set_email