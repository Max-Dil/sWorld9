-- main/services/user/get_email.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local get_email = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/get_email.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if user_id <= 0 then
        logs:write("info",
            string.format("[main/services/user/get_email.lua] Запрошен email гостя. user_id: %d",
                user_id))
        return "", nil
    end

    local row, err, state = postgres:query_one([[
        SELECT email FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/user/get_email.lua] Ошибка запроса почты. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "user.get_failed"
        end

        logs:write("warning",
            string.format("[main/services/user/get_email.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "user.not_found"
    end

    if type(row.email) ~= "string" then
        logs:write("warning",
            string.format("[main/services/user/get_email.lua] Email не является строкой. user_id: %d",
                user_id))
        return "", nil
    end

    return row.email, nil
end

return get_email