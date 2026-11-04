-- main/services/user/remove.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local remove = function (user_id)
    if type(user_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/remove.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    local row, err, state = postgres:query_one([[
        DELETE FROM users WHERE id = $1 RETURNING id
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/user/remove.lua] Не удалось удалить пользователя. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "Не удалось удалить пользователя"
        end

        logs:write("warning", string.format(
            "[services/user/remove.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "Пользователь не найден"
    end

    logs:write("info", string.format(
        "[services/user/remove.lua] Пользователь удалён. user_id: %d",
            user_id))

    return true
end

return remove
