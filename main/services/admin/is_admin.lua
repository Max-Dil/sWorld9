-- main/services/admin/is_admin.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local is_admin = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/admin/is_admin.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "user.id_not_number"
    end

    local row, err, state = postgres:query_one([[
        SELECT is_admin FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/admin/is_admin.lua] Ошибка запроса пользователя. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return false, "admin.check_failed"
        end

        logs:write("warning",
            string.format("[main/services/admin/is_admin.lua] Пользователь не найден. user_id: %d",
                user_id))
        return false, "user.not_found"
    end

    if not row.is_admin then
        logs:write("info",
            string.format("[main/services/admin/is_admin.lua] Пользователь не является администратором. user_id: %d",
                user_id))
        return false, nil
    end

    return true, nil
end

return is_admin